// One statement keeps cash, floats, events and counts in the same server snapshot.
export async function readAgencyReconciliation(query, workspaceId) {
  const [report] = await query(`
    WITH snapshot AS (
      SELECT statement_timestamp() AS observed_at
    ), day_bounds AS (
      SELECT observed_at,
        date_trunc('day', observed_at AT TIME ZONE 'Africa/Dar_es_Salaam') AS local_day
      FROM snapshot
    ), activity AS (
      SELECT
        COUNT(*) FILTER (WHERE e.state = 'SIMULATED_COMPLETED') AS completed,
        COUNT(*) FILTER (WHERE e.state = 'SIMULATED_FAILED') AS failed,
        COALESCE(SUM(o.amount_minor) FILTER (
          WHERE e.state = 'SIMULATED_COMPLETED' AND o.service <> 'REFILL'
        ), 0) AS customer_volume
      FROM day_bounds d
      JOIN ops.agency_events e
        ON e.workspace_id = $1
       AND e.occurred_at >= d.local_day AT TIME ZONE 'Africa/Dar_es_Salaam'
       AND e.occurred_at < (d.local_day + interval '1 day') AT TIME ZONE 'Africa/Dar_es_Salaam'
      JOIN ops.agency_operations o ON o.workspace_id = e.workspace_id AND o.id = e.operation_id
    ), last_cash_movement AS (
      SELECT MAX(e.occurred_at) AS occurred_at
      FROM ops.agency_events e
      JOIN ops.agency_operations o ON o.workspace_id = e.workspace_id AND o.id = e.operation_id
      WHERE e.workspace_id = $1 AND e.state = 'SIMULATED_COMPLETED' AND o.service <> 'REFILL'
    )
    SELECT d.observed_at AS "observedAt", to_char(d.local_day, 'YYYY-MM-DD') AS "businessDate",
      COALESCE(p.cash_minor, 120000000)::text AS "expectedCashMinor",
      a.completed::int AS "completedCount",
      a.failed::int AS "failedCount",
      a.customer_volume::text AS "completedVolumeMinor",
      (SELECT COUNT(*)::int FROM ops.agency_operations
       WHERE workspace_id = $1 AND state IN ('AWAITING_PROVIDER','AWAITING_CASH_HANDOVER')) AS "openCount",
      COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'provider', x.provider,
          'sampleRef', x.sample_ref,
          'floatMinor', COALESCE(f.float_minor, 0)::text
        ) ORDER BY x.provider, x.sample_ref)
        FROM ops.accounts x
        LEFT JOIN ops.agency_float f ON f.workspace_id = x.workspace_id AND f.account_id = x.id
        WHERE x.workspace_id = $1 AND x.state = 'SAMPLE_ACTIVE'
      ), '[]'::jsonb) AS accounts,
      COALESCE(counts.history, '[]'::jsonb) AS "cashCounts",
      counts.latest_at IS NOT NULL AND
        (m.occurred_at IS NULL OR m.occurred_at < counts.latest_at) AS "cashCountCurrent",
      m.occurred_at AS "lastCashMovementAt"
    FROM day_bounds d
    CROSS JOIN activity a
    CROSS JOIN last_cash_movement m
    LEFT JOIN ops.agency_positions p ON p.workspace_id = $1
    CROSS JOIN LATERAL (
        SELECT MAX(c.created_at) AS latest_at, jsonb_agg(jsonb_build_object(
          'sandbox', true,
          'countedMinor', c.counted_minor::text,
          'expectedMinor', c.expected_minor::text,
          'differenceMinor', (c.counted_minor - c.expected_minor)::text,
          'createdAt', c.created_at
        ) ORDER BY c.created_at DESC, c.id DESC) AS history
        FROM (
          SELECT * FROM ops.agency_cash_counts
          WHERE workspace_id = $1 ORDER BY created_at DESC, id DESC LIMIT 10
        ) c
    ) counts
  `, [workspaceId]);
  return {sandbox: true, source: 'SUREPESA_SANDBOX', currency: 'TZS', ...report};
}
