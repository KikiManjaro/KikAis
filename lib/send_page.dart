import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'ais/ais_decoder.dart' show NmeaFormat;
import 'ais_editor_specs.dart';
import 'app_settings.dart';
import 'documentation_content.dart'
    show DocMessageType, docMessageTypeSummary, kDocMessageTypes;
import 'forwarder_service.dart';
import 'host_input_formatter.dart';
import 'l10n_ext.dart';
import 'onboarding/onboarding_tour.dart';
import 'l10n/generated/app_localizations.dart';
import 'labels.dart';
import 'port_input_formatter.dart';
import 'target_config.dart';
import 'themes.dart';
import 'widgets.dart';

/// Send page: manages the list of send destinations. Each destination has its
/// own transport. The list is locked while the forwarder (reception) runs.
class SendPage extends StatefulWidget {
  final ForwarderService? Function() serviceGetter;
  final ValueListenable<bool> running;

  const SendPage({
    super.key,
    required this.serviceGetter,
    required this.running,
  });

  @override
  State<SendPage> createState() => SendPageState();
}

class SendPageState extends State<SendPage> {
  Future<void> _apply(List<TargetConfig> targets) async {
    final settings = context.read<AppSettings>();
    settings.setTargets(targets);
    await widget.serviceGetter()?.setTargets(targets);
  }

  Future<void> _upsert(TargetConfig target) async {
    final settings = context.read<AppSettings>();
    final list = List<TargetConfig>.of(settings.targets);
    final index = list.indexWhere((t) => t.id == target.id);
    if (index == -1) {
      list.add(target);
    } else {
      list[index] = target;
    }
    await _apply(list);
  }

  Future<void> _remove(TargetConfig target) async {
    final settings = context.read<AppSettings>();
    final list = List<TargetConfig>.of(settings.targets)
      ..removeWhere((t) => t.id == target.id);
    await _apply(list);
  }

  void _editTarget(TargetConfig? target) {
    _showEditor(existing: target);
  }

  /// Opens the destination dialog for the guided tour. The tour closes it
  /// without saving; the state is public so the shell can reach it.
  Future<void> openAddDestinationForTour() => _showEditor();

  Future<void> openAddDestinationDialog() => _showEditor();

  void openEditDestination(TargetConfig target) => _editTarget(target);

  void toggleTarget(TargetConfig target) => _toggleCard(target);

  void _toggleCard(TargetConfig target) {
    _upsert(target);
  }

  /// One-line explanation of what the selected protocol actually does.
  static String _modeHelp(AppLocalizations l10n, ForwardProtocol p) =>
      switch (p) {
        ForwardProtocol.udpServer => l10n.sendModeUdpListen,
        ForwardProtocol.udpClient => l10n.sendModeUdpSend,
        ForwardProtocol.tcpClient => l10n.sendModeTcpSend,
        ForwardProtocol.tcpServer => l10n.sendModeTcpListen,
      };

  Future<void> _showEditor({TargetConfig? existing}) async {
    // A listening destination cannot share its port with another listener.
    final settings = context.read<AppSettings>();
    final usedPorts = {
      for (final t in settings.targets)
        if (t.id != existing?.id && _isListenProtocol(t.protocol)) t.port,
    };
    final target = await showDialog<TargetConfig>(
      context: context,
      builder: (ctx) =>
          _TargetEditorDialog(existing: existing, usedPorts: usedPorts),
    );
    if (target == null || !mounted) return;
    await _upsert(target);
  }

  @override
  Widget build(BuildContext context) {
    final targetIds = context.select<AppSettings, List<String>>(
      (s) => [for (final t in s.targets) t.id],
    );
    final appColors =
        Theme.of(context).extension<AppColors>() ?? AppColors.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.tabSend),
        actions: [
          ValueListenableBuilder<bool>(
            valueListenable: widget.running,
            builder: (context, running, _) => onboardingStep(
              context,
              OnboardingStep.sendAdd,
              HoverTooltip(
                message: context.l10n.tooltipSendAdd,
                child: IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: running ? null : () => _showEditor(),
                ),
              ),
            ),
          ),
        ],
      ),
      body: ValueListenableBuilder<bool>(
        valueListenable: widget.running,
        builder: (context, running, _) {
          return AbsorbPointer(
            absorbing: running,
            child: Opacity(
              opacity: running ? 0.6 : 1.0,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  if (running)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 16,
                            color: appColors.warning,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              context.l10n.sendLockedBanner,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (targetIds.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(child: Text(context.l10n.sendEmpty)),
                    )
                  else
                    for (final id in targetIds)
                      _TargetCard(
                        key: ValueKey(id),
                        targetId: id,
                        onToggle: _toggleCard,
                        onEdit: _editTarget,
                        onDelete: _remove,
                      ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Destination editor dialog. Owns its text controllers in a State so they
/// outlive the dialog's closing animation.
class _TargetEditorDialog extends StatefulWidget {
  final TargetConfig? existing;
  final Set<int> usedPorts;

  const _TargetEditorDialog({this.existing, required this.usedPorts});

  @override
  State<_TargetEditorDialog> createState() => _TargetEditorDialogState();
}

class _TargetEditorDialogState extends State<_TargetEditorDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  late final TextEditingController _tagSourceController;
  late ForwardProtocol _protocol;
  late NmeaFormat _sendFormat;
  late Set<int> _allowedTypes;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _hostController = TextEditingController(
      text: existing?.host ?? (existing == null ? '127.0.0.1' : ''),
    );
    _portController = TextEditingController(
      text: (existing?.port ?? 33333).toString(),
    );
    _tagSourceController = TextEditingController(
      text: existing?.tagSourceId ?? '',
    );
    _protocol = existing?.protocol ?? ForwardProtocol.udpClient;
    _sendFormat = existing?.sendFormat ?? NmeaFormat.passthrough;
    _allowedTypes = existing == null
        ? <int>{}
        : <int>{...existing.allowedTypes};
  }

  @override
  void dispose() {
    _nameController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _tagSourceController.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameController.text.trim();
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text) ?? 33333;
    final tagSource = _tagSourceController.text.trim();
    Navigator.pop(
      context,
      TargetConfig(
        id: widget.existing?.id ?? TargetConfig.newId(),
        name: name,
        protocol: _protocol,
        // A listening target accepts every interface; the host is unused.
        host: _isListenProtocol(_protocol) ? '0.0.0.0' : host,
        port: port,
        enabled: widget.existing?.enabled ?? true,
        sendFormat: _sendFormat,
        tagSourceId: tagSource.isEmpty ? null : tagSource,
        allowedTypes: {..._allowedTypes},
      ),
    );
  }

  Future<void> _pickMessageTypes() async {
    final picked = await showDialog<Set<int>>(
      context: context,
      builder: (ctx) => _MessageTypePickerDialog(initialTypes: _allowedTypes),
    );
    if (picked == null || !mounted) return;
    setState(() => _allowedTypes = {...picked});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isNew = widget.existing == null;
    final isListen = _isListenProtocol(_protocol);
    final port = int.tryParse(_portController.text);
    final portValid = port != null && port > 0 && port <= 65535;
    final portTaken = isListen && portValid && widget.usedPorts.contains(port);
    final canSave =
        _nameController.text.trim().isNotEmpty &&
        (isListen || _hostController.text.trim().isNotEmpty) &&
        portValid &&
        !portTaken;
    final scheme = Theme.of(context).colorScheme;

    return onboardingStep(
      context,
      OnboardingStep.sendDialog,
      AlertDialog(
        insetPadding: const EdgeInsets.all(8),
        title: Text(isNew ? l10n.sendAddDestination : l10n.sendEditDestination),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameController,
                decoration: InputDecoration(labelText: l10n.fieldName),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<ForwardProtocol>(
                initialValue: _protocol,
                mouseCursor: WidgetStateMouseCursor.clickable,
                decoration: InputDecoration(labelText: l10n.fieldProtocol),
                items: [
                  for (final p in ForwardProtocol.values)
                    DropdownMenuItem(
                      value: p,
                      child: Text(protocolLabelLocalized(p, l10n)),
                    ),
                ],
                onChanged: (p) {
                  if (p != null) setState(() => _protocol = p);
                },
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  SendPageState._modeHelp(l10n, _protocol),
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (!isListen) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _hostController,
                  decoration: InputDecoration(labelText: l10n.fieldRemoteHost),
                  inputFormatters: [HostInputFormatter()],
                  onChanged: (_) => setState(() {}),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _portController,
                decoration: InputDecoration(
                  labelText: isListen
                      ? l10n.fieldListenPort
                      : l10n.fieldRemotePort,
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  PortInputFormatter(),
                ],
                onChanged: (_) => setState(() {}),
              ),
              if (portTaken)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    l10n.sendPortInUse,
                    style: TextStyle(fontSize: 12, color: scheme.error),
                  ),
                ),
              const SizedBox(height: 12),
              DropdownButtonFormField<NmeaFormat>(
                initialValue: _sendFormat,
                mouseCursor: WidgetStateMouseCursor.clickable,
                decoration: InputDecoration(labelText: l10n.sendFormat),
                items: [
                  for (final f in NmeaFormat.values)
                    DropdownMenuItem(
                      value: f,
                      child: Text(nmeaFormatLabelLocalized(f, l10n)),
                    ),
                ],
                onChanged: (f) {
                  if (f != null) setState(() => _sendFormat = f);
                },
              ),
              if (_sendFormat == NmeaFormat.tag)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextField(
                    controller: _tagSourceController,
                    decoration: InputDecoration(
                      labelText: l10n.fieldTagSourceId,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              HoverTooltip(
                message: l10n.tooltipSendMessageTypes,
                child: InkWell(
                  onTap: _pickMessageTypes,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: l10n.sendMessageTypes,
                      helperText: l10n.sendMessageTypesHint,
                      helperMaxLines: 2,
                      suffixIcon: const Icon(Icons.tune, size: 18),
                    ),
                    isEmpty: false,
                    child: Text(
                      _allowedTypes.isEmpty
                          ? l10n.sendMessageTypesAll
                          : l10n.sendTypesFiltered(_allowedTypes.length),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.fieldCancel),
          ),
          FilledButton(
            onPressed: canSave ? _save : null,
            child: Text(isNew ? l10n.fieldAdd : l10n.sendSave),
          ),
        ],
      ),
    );
  }
}

/// Searchable picker for the AIS message types allowed on a destination.
class _MessageTypePickerDialog extends StatefulWidget {
  final Set<int> initialTypes;

  const _MessageTypePickerDialog({required this.initialTypes});

  @override
  State<_MessageTypePickerDialog> createState() =>
      _MessageTypePickerDialogState();
}

class _MessageTypePickerDialogState extends State<_MessageTypePickerDialog> {
  static final Set<int> _allTypes = {
    for (var type = 1; type <= 27; type++) type,
  };
  static final Map<int, DocMessageType> _docsByType = {
    for (final doc in kDocMessageTypes) doc.type: doc,
  };

  late Set<int> _selected;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final initial = widget.initialTypes;
    _selected = (initial.isEmpty || initial.length == _allTypes.length)
        ? {..._allTypes}
        : {...initial};
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final query = _query.trim().toLowerCase();
    final allSelected = _selected.length == _allTypes.length;
    final types = [
      for (var type = 1; type <= 27; type++)
        if (query.isEmpty ||
            '$type'.contains(query) ||
            editorMessageTypeLabel(type, l10n).toLowerCase().contains(query))
          type,
    ];

    return AlertDialog(
      title: Text(l10n.sendMessageTypes),
      content: SizedBox(
        width: 460,
        height: 480,
        child: Column(
          children: [
            TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search, size: 18),
                hintText: l10n.sendMessageTypesSearch,
                isDense: true,
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 8),
            HoverTooltip(
              message: l10n.sendMessageTypesHint,
              child: CheckboxListTile(
                key: const ValueKey('message-type-all'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                tristate: true,
                title: Text(l10n.sendMessageTypesAll),
                value: allSelected ? true : (_selected.isEmpty ? false : null),
                onChanged: (_) {
                  setState(() {
                    _selected = allSelected ? <int>{} : {..._allTypes};
                  });
                },
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: types.isEmpty
                  ? Center(child: Text(l10n.mapNoResults))
                  : ListView.builder(
                      itemCount: types.length,
                      itemBuilder: (context, index) {
                        final type = types[index];
                        final doc = _docsByType[type];
                        final tile = CheckboxListTile(
                          key: ValueKey('message-type-$type'),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(editorMessageTypeLabel(type, l10n)),
                          value: _selected.contains(type),
                          onChanged: (selected) {
                            setState(() {
                              final next = {..._selected};
                              if (selected == true) {
                                next.add(type);
                              } else {
                                next.remove(type);
                              }
                              _selected = next;
                            });
                          },
                        );
                        if (doc == null) return tile;
                        return HoverTooltip(
                          message: docMessageTypeSummary(doc, l10n),
                          child: tile,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.fieldCancel),
        ),
        FilledButton(
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  allSelected ? <int>{} : {..._selected},
                ),
          child: Text(l10n.mapApply),
        ),
      ],
    );
  }
}

/// Whether [protocol] makes KikAis listen on its own port (server role)
/// rather than connect out to a remote endpoint (client role).
bool _isListenProtocol(ForwardProtocol protocol) =>
    protocol == ForwardProtocol.udpServer ||
    protocol == ForwardProtocol.tcpServer;

/// Endpoint shown on a destination card: the listen port for a server role,
/// the remote endpoint for a client role.
String targetEndpointLabel(BuildContext context, TargetConfig target) =>
    _isListenProtocol(target.protocol)
    ? '${context.l10n.fieldListenPort} ${target.port}'
    : '${target.host}:${target.port}';

TargetConfig? _targetById(AppSettings settings, String id) {
  for (final target in settings.targets) {
    if (target.id == id) return target;
  }
  return null;
}

/// A single destination card. It watches only its own [TargetConfig] from
/// [AppSettings] (via [context.select]), so toggling a switch rebuilds just
/// this card instead of the whole page and the entire application.
class _TargetCard extends StatelessWidget {
  final String targetId;
  final ValueChanged<TargetConfig> onToggle;
  final ValueChanged<TargetConfig?> onEdit;
  final ValueChanged<TargetConfig> onDelete;

  const _TargetCard({
    super.key,
    required this.targetId,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final target = context.select<AppSettings, TargetConfig?>(
      (s) => _targetById(s, targetId),
    );
    if (target == null) return const SizedBox.shrink();

    final appColors =
        Theme.of(context).extension<AppColors>() ?? AppColors.dark;
    final typeSummary = (target.allowedTypes.toList()..sort())
        .map((type) => editorMessageTypeLabel(type, context.l10n))
        .join('\n');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TintedCard(
        accent: target.enabled ? appColors.success : Colors.grey,
        child: Row(
          children: [
            HoverTooltip(
              message: context.l10n.tooltipSendToggle,
              child: Switch(
                value: target.enabled,
                onChanged: (v) => onToggle(target.copyWith(enabled: v)),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    target.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${protocolLabelLocalized(target.protocol, context.l10n)} · '
                    '${nmeaFormatLabelLocalized(target.sendFormat, context.l10n)}',
                    style: const TextStyle(fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    targetEndpointLabel(context, target),
                    style: const TextStyle(fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (target.allowedTypes.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    HoverTooltip(
                      message: typeSummary,
                      child: Text(
                        context.l10n.sendTypesFiltered(
                          target.allowedTypes.length,
                        ),
                        style: const TextStyle(fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            HoverTooltip(
              message: context.l10n.tooltipSendEdit,
              child: IconButton(
                icon: const Icon(Icons.edit_outlined, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: () => onEdit(target),
              ),
            ),
            HoverTooltip(
              message: context.l10n.tooltipSendDelete,
              child: IconButton(
                icon: const Icon(Icons.delete_outline, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: () => onDelete(target),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
