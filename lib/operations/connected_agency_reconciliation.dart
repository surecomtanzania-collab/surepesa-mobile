import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme.dart';
import '../widgets/common.dart';
import 'api.dart';
import 'connected_dashboard.dart';
import 'provider_mark.dart';

class ConnectedAgencyReconciliationPage extends StatefulWidget {
  const ConnectedAgencyReconciliationPage({
    super.key,
    required this.scope,
    required this.controller,
    required this.recordCount,
  });

  final OperationsScope scope;
  final ConnectedDashboardController controller;
  final Future<void> Function(ConnectedSnapshot) recordCount;

  @override
  State<ConnectedAgencyReconciliationPage> createState() =>
      _ConnectedAgencyReconciliationPageState();
}

class _ConnectedAgencyReconciliationPageState
    extends State<ConnectedAgencyReconciliationPage> {
  late Future<AgencyReconciliation> _report = _read();
  bool _recording = false;

  Future<AgencyReconciliation> _read() async => AgencyReconciliation.fromJson(
        await widget.controller.api.agencyReconciliation(widget.scope),
      );

  Future<void> _refresh() async {
    if (_recording) return;
    setState(() => _recording = true);
    await widget.controller.load(workspaceId: widget.scope.id);
    if (mounted) {
      setState(() {
        _recording = false;
        _report = _read();
      });
    }
  }

  Future<void> _record(ConnectedSnapshot snapshot) async {
    setState(() => _recording = true);
    try {
      await widget.recordCount(snapshot);
    } finally {
      if (mounted) {
        setState(() {
          _recording = false;
          _report = _read();
        });
      }
    }
  }

  Widget _moneyRow(String label, BigInt value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label)),
          Flexible(
              child: Text(displayTzs(value),
                  textAlign: TextAlign.end, style: moneyStyle())),
        ]),
      );

  Widget _count(CashCountSnapshot count, String label) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(DateFormat('dd MMM · HH:mm:ss')
              .format(count.recordedAt.toLocal())),
          _moneyRow('Expected at count', count.expectedMinor),
          _moneyRow('Counted cash', count.countedMinor),
          _moneyRow('Difference', count.differenceMinor),
        ],
      );

  Widget _summary(AgencyReconciliation r) {
    final controller = widget.controller;
    final snapshot = controller.snapshot;
    final canRecord = r.openCount == 0 &&
        controller.canWrite &&
        snapshot?.scope.id == widget.scope.id &&
        !snapshot!.activity.any((entry) => entry.agencyOpen);
    final needsReview =
        controller.recovery != null || controller.outcomeUncertain;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(widget.scope.displayName,
          style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 4),
      Text('${r.businessDate} · Tanzania business day'),
      Text(
          'Server checked ${DateFormat('HH:mm:ss').format(r.observedAt.toLocal())} · Sandbox'),
      const SizedBox(height: 14),
      SpCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionHeader(title: 'Cash reconciliation'),
        _moneyRow('Expected cash now', r.expectedCash),
        const Divider(),
        if (r.counts.isEmpty)
          const Text('No sample cash count recorded.')
        else
          _count(r.counts.first,
              r.hasCurrentCount ? 'Latest count' : 'Count before cash moved'),
        const SizedBox(height: 12),
        if (r.openCount > 0)
          const Text('Resolve open activity before recording a cash count.')
        else if (needsReview)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Review the saved action in workspace'),
          )
        else
          OutlinedButton(
            onPressed: canRecord ? () => _record(snapshot) : null,
            child: const Text('Record sample cash count'),
          ),
        if (r.counts.length > 1)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Cash count history'),
            children: [
              for (final prior in r.counts.skip(1)) ...[
                const Divider(),
                _count(prior, 'Previous count'),
              ],
            ],
          ),
      ])),
      const SizedBox(height: 14),
      SpCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionHeader(title: 'Activity for the business day'),
        _moneyRow('Completed customer volume', r.completedVolume),
        Text('${r.completedCount} completed · ${r.failedCount} failed'),
        Text('${r.openCount} open across all dates'),
      ])),
      const SizedBox(height: 14),
      SpCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionHeader(title: 'Float by provider account'),
          if (r.accounts.isEmpty)
            const Text('No active sample provider accounts.'),
          for (final account in r.accounts)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: ProviderMark(account.provider),
              title: Text(account.provider),
              subtitle: Text(account.reference),
              trailing:
                  Text(displayTzs(account.float), style: moneyStyle(size: 13)),
            ),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: SpColors.ground,
        appBar: AppBar(title: const Text('Reconciliation'), actions: [
          IconButton(
              tooltip: 'Refresh reconciliation',
              onPressed: _recording ? null : _refresh,
              icon: const Icon(Icons.refresh)),
        ]),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) => FutureBuilder<AgencyReconciliation>(
              future: _report,
              builder: (context, result) {
                if (_recording ||
                    result.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final report = result.data;
                if (result.hasError ||
                    report == null ||
                    widget.controller.failure != null) {
                  return Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Server reconciliation data is unavailable.'),
                    OutlinedButton(
                        onPressed: _refresh,
                        child: const Text('Try refreshing')),
                  ]));
                }
                return _summary(report);
              },
            ),
          ),
        ))),
      );
}
