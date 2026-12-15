import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../widgets/common.dart';
import 'api.dart';
import 'connected_dashboard.dart';
import 'provider_mark.dart';

const _banks = {'CRDB', 'NMB', 'NBC'};
const _mobileMoney = {'M-Pesa', 'Mixx by Yas', 'Airtel Money', 'HaloPesa'};
final _sampleReference = RegExp(r'^SAMPLE-[A-Za-z0-9-]{1,30}$');

class ConnectedWakalaConnections extends StatefulWidget {
  const ConnectedWakalaConnections({
    super.key,
    required this.controller,
    required this.scope,
  });

  final ConnectedDashboardController controller;
  final OperationsScope scope;

  @override
  State<ConnectedWakalaConnections> createState() =>
      _ConnectedWakalaConnectionsState();
}

class _ConnectedWakalaConnectionsState
    extends State<ConnectedWakalaConnections> {
  final _form = GlobalKey<FormState>();
  final _reference = TextEditingController();
  late Future<_ConnectionData> _data = _fetch();
  String? _provider;
  AgencyIdentifier _type = AgencyIdentifier.agentNumber;
  _AgencyMatch? _match;
  String? _lookupError;
  bool _lookingUp = false;
  SampleConnectionOutcome _outcome = SampleConnectionOutcome.approved;
  bool _busy = false;

  ConnectedDashboardController get _controller => widget.controller;
  bool get _writable =>
      _controller.canWrite && _controller.snapshot?.scope.id == widget.scope.id;

  void _clearMatch() {
    _match = null;
    _lookupError = null;
  }

  Future<_ConnectionData> _fetch() async {
    final api = _controller.api;
    final data = await Future.wait([
      api.providerCatalog(widget.scope),
      api.providerConnections(widget.scope),
      api.bankDevices(widget.scope),
    ]);
    return _ConnectionData(data);
  }

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  Future<void> _write(Future<void> Function(ConnectedSnapshot) action) async {
    final current = _controller.snapshot;
    if (_busy || _lookingUp || !_writable) {
      return;
    }
    setState(() => _busy = true);
    try {
      await action(current!);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Refresh the workspace and try again.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _data = _fetch();
          _busy = false;
        });
      }
    }
  }

  Future<void> _lookup() async {
    final provider = _provider;
    if (!_writable ||
        _busy ||
        _lookingUp ||
        provider == null ||
        _form.currentState?.validate() != true) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _clearMatch();
      _lookingUp = true;
    });
    try {
      final result = await _controller.api.lookupSampleAgency(widget.scope,
          provider: provider, type: _type, identifier: _reference.text.trim());
      if (result['sandbox'] != true ||
          result['source'] != 'SUREPESA_SANDBOX' ||
          !result.containsKey('match')) {
        throw const FormatException('Unexpected agency lookup source');
      }
      final raw = result['match'];
      final match = raw == null ? null : _AgencyMatch(raw as Map, provider);
      if (mounted && _writable) {
        setState(() {
          _match = match;
          if (match == null) {
            _lookupError =
                'No sample agency matched this provider and identifier.';
          }
        });
      }
    } catch (_) {
      if (mounted)
        setState(() => _lookupError = 'Lookup unavailable. Try again.');
    } finally {
      if (mounted) setState(() => _lookingUp = false);
    }
  }

  void _request(bool bank) {
    final match = _match;
    if (!_writable || _lookingUp || _busy || match == null || _provider == null)
      return;
    final provider = _provider!;
    final outcome = _outcome;
    setState(_clearMatch);
    _write((current) => _controller.requestAgencyConnection(
          current,
          provider: provider,
          reference: match.reference,
          bank: bank,
          outcome: outcome,
        ));
  }

  Future<void> _showProfile(_Attempt attempt) async {
    final accountId = attempt.accountId;
    if (!_writable || accountId == null) return;
    final profile =
        _controller.api.providerProfile(widget.scope, accountId).then((json) {
      final minor = json['sandboxFloatMinor'];
      final observed = DateTime.tryParse(json['observedAt'] as String? ?? '');
      if (json['sandbox'] != true ||
          json['source'] != 'SUREPESA_SANDBOX' ||
          json['verification'] != 'SAMPLE_VERIFIED' ||
          json['currency'] != 'TZS' ||
          json['accountId'] != accountId ||
          json['provider'] != attempt.provider ||
          json['sampleRef'] != attempt.reference ||
          observed == null ||
          minor is! String ||
          !RegExp(r'^\d{1,19}$').hasMatch(minor)) {
        throw const FormatException('Unexpected synchronized profile');
      }
      final identity = json['agencyIdentity'];
      final match = identity == null
          ? null
          : _AgencyMatch(
              {
                ...(identity as Map),
                'provider': attempt.provider,
                'sampleRef': attempt.reference
              },
              attempt.provider,
            );
      final padded = minor.padLeft(3, '0');
      final float =
          '${padded.substring(0, padded.length - 2)}.${padded.substring(padded.length - 2)}';
      return (identity: match, float: float, observed: observed);
    });
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Synchronized sample profile'),
        content: FutureBuilder(
          future: profile,
          builder: (context, result) {
            if (result.hasError)
              return const Text(
                  'Could not read the sample profile. Close and retry.');
            final data = result.data;
            if (data == null) return const LinearProgressIndicator();
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(data.identity?.name ?? attempt.provider),
                if (data.identity case final identity?) ...[
                  Text(identity.outlet),
                  Text(identity.outletRef),
                ],
                Text('Sample float · TZS ${data.float}'),
                Text('Synced · ${data.observed.toUtc().toIso8601String()}'),
              ],
            );
          },
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'))
        ],
      ),
    );
  }

  Future<void> _deviceAction(_Attempt attempt, {required bool activate}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(activate
            ? 'Activate this sample device?'
            : 'Revoke this sample device?'),
        content: Text(
          activate
              ? '${attempt.provider} · ${attempt.reference}\n\nActivate this sandbox session to use the bank’s sample services.'
              : '${attempt.provider} · ${attempt.reference}\n\nThis session will need a new approval to use the account again.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
                activate ? 'Activate sample device' : 'Revoke sample device'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      await _write((current) => _controller
          .changeAgencyDevice(current, attempt.id, activate: activate));
    }
  }

  Widget _attemptTile(_Attempt attempt, bool writable) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SpCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              ProviderMark(attempt.provider),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(attempt.provider, style: moneyStyle(size: 15))),
            ]),
            const SizedBox(height: 6),
            Text(attempt.reference),
            Text(attempt.label, style: const TextStyle(color: SpColors.ink2)),
            if (attempt.accountId != null &&
                ['SAMPLE_ACTIVE', 'SAMPLE_VERIFIED'].contains(attempt.state))
              TextButton(
                key: ValueKey('profile-${attempt.id}'),
                onPressed: writable ? () => _showProfile(attempt) : null,
                child: const Text('View synchronized profile'),
              ),
            if (attempt.activatable)
              TextButton(
                onPressed: writable
                    ? () => _deviceAction(attempt, activate: true)
                    : null,
                child: const Text('Activate this device'),
              ),
            if (attempt.bank && attempt.state == 'SAMPLE_ACTIVE')
              TextButton(
                onPressed: writable
                    ? () => _deviceAction(attempt, activate: false)
                    : null,
                child: const Text('Revoke this device'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Connect Wakala accounts')),
        backgroundColor: SpColors.ground,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 610),
              child: ListenableBuilder(
                listenable: _controller,
                builder: (context, _) => FutureBuilder<_ConnectionData>(
                  future: _data,
                  builder: (context, result) {
                    if (result.connectionState != ConnectionState.done ||
                        _busy) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final data = result.data;
                    if (result.hasError || data == null) {
                      return Center(
                          child: OutlinedButton(
                        onPressed: () => setState(() => _data = _fetch()),
                        child: const Text('Refresh agency connections'),
                      ));
                    }
                    final options = data.providers[_provider];
                    final bank = options?.length == 1;
                    final writable = _writable && !_lookingUp;
                    final needsReview = _controller.outcomeUncertain ||
                        _controller.recovery != null;
                    return ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const Text(
                            'Sandbox · use the sample identifiers shown below.'),
                        if (needsReview) ...[
                          const Text(
                              'Review the original action on the workspace screen before continuing.'),
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Return to workspace'),
                          ),
                        ] else if (_controller.notice case final String notice)
                          Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(notice)),
                        const SizedBox(height: 12),
                        SpCard(
                          child: Form(
                            key: _form,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SectionHeader(
                                    title: 'Existing agency account'),
                                const SizedBox(height: 10),
                                DropdownButtonFormField<String>(
                                  initialValue:
                                      data.providers.containsKey(_provider)
                                          ? _provider
                                          : null,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                      labelText: 'Provider'),
                                  items: [
                                    for (final name in data.providers.keys)
                                      DropdownMenuItem(
                                          value: name, child: Text(name)),
                                  ],
                                  onChanged: writable
                                      ? (value) => setState(() {
                                            _provider = value;
                                            _type =
                                                AgencyIdentifier.agentNumber;
                                            _reference.clear();
                                            _clearMatch();
                                          })
                                      : null,
                                ),
                                if (options != null) ...[
                                  const SizedBox(height: 12),
                                  DropdownButtonFormField<AgencyIdentifier>(
                                    key: ValueKey(_provider),
                                    initialValue: _type,
                                    decoration: const InputDecoration(
                                        labelText: 'Identifier type'),
                                    items: [
                                      for (final type in options.keys)
                                        DropdownMenuItem(
                                            value: type,
                                            child: Text(
                                              type ==
                                                      AgencyIdentifier
                                                          .agentNumber
                                                  ? 'Agent number'
                                                  : 'Agency line',
                                            )),
                                    ],
                                    onChanged: writable
                                        ? (value) {
                                            if (value != null)
                                              setState(() {
                                                _type = value;
                                                _reference.clear();
                                                _clearMatch();
                                              });
                                          }
                                        : null,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _reference,
                                    enabled: writable,
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    maxLength: 37,
                                    onChanged: (_) => setState(_clearMatch),
                                    decoration: InputDecoration(
                                      labelText:
                                          _type == AgencyIdentifier.agentNumber
                                              ? 'Sample agent number'
                                              : 'Sample agency line',
                                      helperText: options[_type],
                                    ),
                                    validator: (value) => _sampleReference
                                            .hasMatch(value?.trim() ?? '')
                                        ? null
                                        : 'Enter a reference starting with SAMPLE-.',
                                  ),
                                  OutlinedButton(
                                    onPressed: writable ? _lookup : null,
                                    child: Text(_lookingUp
                                        ? 'Looking up sample agency…'
                                        : 'Find sample agency'),
                                  ),
                                  if (_lookupError case final error?)
                                    Text(error),
                                  if (_match case final match?) ...[
                                    const SizedBox(height: 12),
                                    const Text('Verified sample agency'),
                                    Text(match.name),
                                    Text(match.outlet),
                                    Text(match.outletRef),
                                    const SizedBox(height: 12),
                                    DropdownButtonFormField<
                                        SampleConnectionOutcome>(
                                      initialValue: _outcome,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'Simulated provider response'),
                                      items: [
                                        for (final outcome
                                            in SampleConnectionOutcome.values)
                                          DropdownMenuItem(
                                              value: outcome,
                                              child: Text(outcome.name)),
                                      ],
                                      onChanged: writable
                                          ? (value) {
                                              if (value != null)
                                                setState(
                                                    () => _outcome = value);
                                            }
                                          : null,
                                    ),
                                    if (bank)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 9),
                                        child: Text(
                                            'After approval, activate this sample device.'),
                                      ),
                                    const SizedBox(height: 12),
                                    FilledButton(
                                      onPressed: writable
                                          ? () => _request(bank)
                                          : null,
                                      child: Text(bank
                                          ? 'Request bank approval'
                                          : 'Authorize sample account'),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const SectionHeader(
                            title: 'Bank devices on this session'),
                        if (data.bankDevices.isEmpty)
                          const Text('No sample bank registrations yet.'),
                        for (final attempt in data.bankDevices)
                          _attemptTile(attempt, writable),
                        const SizedBox(height: 16),
                        const SectionHeader(
                            title: 'Mobile money connection requests'),
                        if (data.mobileRequests.isEmpty)
                          const Text('No sample mobile money requests yet.'),
                        for (final attempt in data.mobileRequests)
                          _attemptTile(attempt, writable),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
}

class _ConnectionData {
  _ConnectionData(List<Map<String, dynamic>> data) {
    for (final row in _rows(data[0], 'providers')) {
      final name = row['provider'];
      final bank = row['requiresBankDevice'];
      if (name is! String ||
          bank is! bool ||
          row['mode'] != 'SIMULATED' ||
          row['liveEnabled'] != false ||
          !(bank ? _banks : _mobileMoney).contains(name) ||
          providers.containsKey(name)) {
        throw const FormatException('Invalid Wakala provider catalog');
      }
      final samples = row['sampleAgencyIdentifiers'] as Map;
      final number = samples['AGENT_NUMBER'] as String;
      final line = samples['AGENCY_LINE'] as String?;
      if (!_sampleReference.hasMatch(number) ||
          (bank
              ? line != null
              : line == null || !_sampleReference.hasMatch(line))) {
        throw const FormatException('Invalid Wakala identifier options');
      }
      providers[name] = {
        AgencyIdentifier.agentNumber: number,
        if (line != null) AgencyIdentifier.agencyLine: line,
      };
    }
    mobileRequests = [
      for (final row in _rows(data[1], 'attempts'))
        if (_mobileMoney.contains(row['provider'])) _Attempt(row, bank: false),
    ];
    bankDevices = [
      for (final row in _rows(data[2], 'registrations'))
        _Attempt(row, bank: true),
    ];
  }

  final providers = <String, Map<AgencyIdentifier, String>>{};
  late final List<_Attempt> mobileRequests;
  late final List<_Attempt> bankDevices;

  static Iterable<Map<String, dynamic>> _rows(
          Map<String, dynamic> body, String key) =>
      (body[key] as List).cast<Map<String, dynamic>>();
}

class _AgencyMatch {
  _AgencyMatch(Map row, String expectedProvider)
      : reference = row['sampleRef'] as String,
        name = row['displayName'] as String,
        outlet = row['outletName'] as String,
        outletRef = row['outletRef'] as String {
    if (row['provider'] != expectedProvider ||
        row['role'] != 'AGENT' ||
        row['status'] != 'SAMPLE_ACTIVE' ||
        name.trim().isEmpty ||
        outlet.trim().isEmpty ||
        !_sampleReference.hasMatch(outletRef) ||
        !_sampleReference.hasMatch(reference)) {
      throw const FormatException('Invalid sample agency identity');
    }
  }

  final String reference, name, outlet, outletRef;
}

class _Attempt {
  _Attempt(Map<String, dynamic> row, {required this.bank})
      : id = OperationsApi.requireUuid(row['id'] as String),
        provider = row['provider'] as String,
        reference = row['sampleRef'] as String,
        state = row['state'] as String,
        accountId = row['accountId'] == null
            ? null
            : OperationsApi.requireUuid(row['accountId'] as String),
        expires =
            bank ? DateTime.parse(row['activationExpiresAt'] as String) : null {
    final states = {
      'SAMPLE_PENDING',
      'SAMPLE_DENIED',
      'SAMPLE_UNAVAILABLE',
      if (bank) ...['SAMPLE_APPROVED', 'SAMPLE_ACTIVE', 'REVOKED'] else
        'SAMPLE_VERIFIED',
    };
    if (row['sandbox'] != true ||
        !(bank ? _banks : _mobileMoney).contains(provider) ||
        !_sampleReference.hasMatch(reference) ||
        !states.contains(state)) {
      throw const FormatException('Invalid sample connection');
    }
  }

  final bool bank;
  final String id, provider, reference, state;
  final String? accountId;
  final DateTime? expires;

  bool get activatable =>
      state == 'SAMPLE_APPROVED' && expires!.isAfter(DateTime.now());

  String get label => switch (state) {
        'SAMPLE_APPROVED' => activatable
            ? 'Approved · device activation required'
            : 'Sample approval expired',
        'SAMPLE_ACTIVE' => 'Sample device active',
        'SAMPLE_VERIFIED' => 'Sample account linked',
        'SAMPLE_PENDING' => 'Awaiting sample approval',
        'SAMPLE_DENIED' => 'Sample approval denied',
        'SAMPLE_UNAVAILABLE' => 'Sample provider unavailable',
        'REVOKED' => 'Sample device revoked',
        _ => throw StateError('Invalid sample state'),
      };
}
