import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../core/theme.dart';
import '../widgets/common.dart';
import 'api.dart';
import 'connected_dashboard.dart';
import 'provider_mark.dart';

class ConnectedAgencyRecordPage extends StatefulWidget {
  const ConnectedAgencyRecordPage({
    super.key,
    required this.controller,
    required this.scope,
    required this.record,
  });

  final ConnectedDashboardController controller;
  final OperationsScope scope;
  final ConnectedActivity record;

  @override
  State<ConnectedAgencyRecordPage> createState() =>
      _ConnectedAgencyRecordPageState();
}

class _ConnectedAgencyRecordPageState extends State<ConnectedAgencyRecordPage> {
  ConnectedDashboardController get _controller => widget.controller;
  late Future<_AgencyStatus> _status = _read();
  bool _busy = false;

  Future<_AgencyStatus> _read() async {
    final body = await _controller.api.transactionStatus(
      widget.scope,
      widget.record.id,
    );
    final account = _current?.accounts
        .where((entry) => entry.id == widget.record.accountId)
        .firstOrNull;
    return _AgencyStatus(body, widget.record, account?.provider);
  }

  ConnectedSnapshot? get _current {
    final current = _controller.snapshot;
    return current?.scope.id == widget.scope.id ? current : null;
  }

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() => _busy = true);
    await _controller.load(workspaceId: widget.scope.id);
    if (mounted)
      setState(() {
        _status = _read();
        _busy = false;
      });
  }

  Future<void> _apply(_AgencyStatus checked, {bool? success}) async {
    final handover = success == null;
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(handover
            ? 'Record sample cash handover?'
            : success
                ? 'Simulate confirmation?'
                : 'Simulate failure?'),
        content: Text(
          handover
              ? 'Record the handover after giving the sample cash.\n\n${displayTzs(widget.record.amountMinor)}'
              : 'Apply a test response to this existing transaction.\n\n${displayTzs(widget.record.amountMinor)}',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
                handover ? 'Record sample handover' : 'Confirm sample action'),
          ),
        ],
      ),
    );
    if (!mounted || approved != true || _busy || !_controller.canWrite) return;
    final snapshot = _current;
    final record =
        snapshot?.activity.where((r) => r.id == widget.record.id).firstOrNull;
    if (record == null || record.state != checked.state) {
      await _refresh();
      return;
    }
    setState(() => _busy = true);
    try {
      if (handover) {
        await _controller.handover(snapshot!, record);
      } else {
        await _controller.simulateProvider(snapshot!, record, success);
      }
    } on StateError {
      await _controller.load(workspaceId: widget.scope.id);
    } finally {
      if (mounted)
        setState(() {
          _status = _read();
          _busy = false;
        });
    }
  }

  Future<void> _reviewReceipt(RecoveryReceipt receipt) async {
    if (_busy ||
        !_controller.canAcknowledge ||
        !identical(_controller.recovery, receipt)) return;
    setState(() => _busy = true);
    await _controller.acknowledgeReceipt();
    if (mounted) {
      setState(() {
        _status = _read();
        _busy = false;
      });
    }
  }

  Widget _details(_AgencyStatus checked) {
    final current =
        _current?.activity.where((r) => r.id == widget.record.id).firstOrNull;
    final canAct = _controller.canWrite && current?.state == checked.state;
    final needsReview =
        _controller.outcomeUncertain || _controller.recovery != null;
    final receipt = _controller.recovery;
    final ownReceipt = receipt != null &&
        receipt.workspaceId == widget.scope.id &&
        receipt.recordId == widget.record.id &&
        receipt.state == checked.state &&
        receipt.amountMinor == widget.record.amountMinor &&
        _controller.canAcknowledge;
    final isHandover = checked.state == 'AWAITING_CASH_HANDOVER';
    final isPending = checked.state == 'AWAITING_PROVIDER';
    final refill = widget.record.kind == 'REFILL';
    final creditedAccount = refill &&
            checked.state == 'SIMULATED_COMPLETED' &&
            current?.state == checked.state
        ? _current?.accounts
            .where(
                (account) => account.id == current?.accountId && account.active)
            .firstOrNull
        : null;
    return ListView(padding: const EdgeInsets.all(16), children: [
      SpCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ProviderMark(checked.provider),
          const SizedBox(width: 10),
          Expanded(
              child: Text(checked.provider,
                  style: Theme.of(context).textTheme.titleMedium)),
        ]),
        const SizedBox(height: 12),
        Text(checked.label, style: Theme.of(context).textTheme.titleLarge),
        Text(widget.record.kind.replaceAll('_', ' ')),
        const SizedBox(height: 8),
        Text(displayTzs(widget.record.amountMinor),
            style: moneyStyle(size: 26)),
        const SizedBox(height: 12),
        Text('Reference · ${widget.record.description}'),
        Text('Record ID · ${widget.record.id}'),
        Text(
            'Server checked ${DateFormat('dd MMM · HH:mm:ss').format(checked.observed.toLocal())}'),
        const SizedBox(height: 6),
        const Text('SurePesa sandbox record · sample transaction only.'),
        if (refill && isPending)
          const Text('The sample provider has not credited this request yet.'),
        if (creditedAccount?.floatMinor case final float?)
          Text(
              'Current ${creditedAccount!.provider} sample float · ${displayTzs(float)}'),
        TextButton.icon(
          onPressed: () async {
            final record = widget.record;
            await Clipboard.setData(ClipboardData(
              text:
                  'SurePesa sandbox record\n${checked.provider} · ${record.kind.replaceAll('_', ' ')}\n'
                  '${displayTzs(record.amountMinor)} · ${checked.label}\n'
                  'Reference: ${record.description}\nRecord ID: ${record.id}',
            ));
            if (mounted)
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Sample record copied.')),
              );
          },
          icon: const Icon(Icons.copy_outlined),
          label: const Text('Copy sample record'),
        ),
      ])),
      const SizedBox(height: 14),
      if (ownReceipt) ...[
        Text('Saved action · ${receipt.action.replaceAll('_', ' ')}'),
        FilledButton(
          onPressed: () => _reviewReceipt(receipt),
          child: const Text('Review receipt and continue'),
        ),
      ] else if (needsReview) ...[
        const Text(
            'Review the original action on the workspace screen before continuing.'),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Return to workspace')),
      ] else if (isPending || isHandover) ...[
        if (!canAct)
          const Text(
              'Refresh the workspace to bring the transaction up to date.')
        else if (isHandover)
          FilledButton(
            onPressed: () => _apply(checked),
            child: const Text('Review sample cash handover'),
          )
        else ...[
          FilledButton(
            onPressed: () => _apply(checked, success: true),
            child: const Text('Simulate provider confirmation'),
          ),
          TextButton(
            onPressed: () => _apply(checked, success: false),
            child: const Text('Simulate failure'),
          ),
        ],
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: SpColors.ground,
        appBar: AppBar(title: const Text('Transaction'), actions: [
          IconButton(
            tooltip: 'Refresh transaction status',
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ]),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListenableBuilder(
            listenable: _controller,
            builder: (context, _) => FutureBuilder<_AgencyStatus>(
              future: _status,
              builder: (context, result) {
                if (_busy || result.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final checked = result.data;
                if (result.hasError ||
                    checked == null ||
                    _controller.failure != null) {
                  return Center(
                      child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Server status could not be verified.'),
                      OutlinedButton(
                          onPressed: _refresh,
                          child: const Text('Try refreshing')),
                    ]),
                  ));
                }
                return _details(checked);
              },
            ),
          ),
        ))),
      );
}

class _AgencyStatus {
  _AgencyStatus(Map<String, dynamic> row, ConnectedActivity record,
      String? expectedProvider)
      : provider = row['provider'] as String,
        state = row['recordedState'] as String,
        observed = DateTime.parse(row['observedAt'] as String) {
    const phases = {
      'AWAITING_PROVIDER': 'PENDING',
      'AWAITING_CASH_HANDOVER': 'CASH_HANDOVER_REQUIRED',
      'SIMULATED_COMPLETED': 'SAMPLE_COMPLETED',
      'SIMULATED_FAILED': 'SAMPLE_FAILED',
    };
    if (row['sandbox'] != true ||
        row['source'] != 'SUREPESA_SANDBOX' ||
        row['recordId'] != record.id ||
        row['currency'] != 'TZS' ||
        row['amountMinor'] != record.amountMinor.toString() ||
        row['externalProviderStatus'] != 'NOT_CONNECTED' ||
        row['actualPaymentConfirmed'] != false ||
        provider.trim().isEmpty ||
        (expectedProvider != null && provider != expectedProvider) ||
        !phases.containsKey(state) ||
        row['phase'] != phases[state] ||
        (state == 'AWAITING_CASH_HANDOVER' && record.kind != 'CASH_OUT')) {
      throw const FormatException('Invalid Wakala transaction status');
    }
  }

  final String provider, state;
  final DateTime observed;

  String get label => switch (state) {
        'AWAITING_PROVIDER' => 'Awaiting sample provider',
        'AWAITING_CASH_HANDOVER' => 'Sample cash handover pending',
        'SIMULATED_COMPLETED' => 'Sample transaction completed',
        'SIMULATED_FAILED' => 'Sample transaction failed',
        _ => throw StateError('Unrecognized sample transaction status'),
      };
}
