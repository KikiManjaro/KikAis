import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../ais_editor_specs.dart';
import '../app_settings.dart';
import '../decoder_tools.dart';
import '../documentation_page.dart';
import '../l10n_ext.dart';
import '../widgets.dart';
import 'mini_command.dart';
import 'mini_common.dart';
import 'mini_runtime.dart';
import 'quick_decode.dart';

class ToolsLens extends StatefulWidget {
  final MiniRuntime runtime;
  final ValueChanged<DecoderTool> onOpenTool;

  const ToolsLens({super.key, required this.runtime, required this.onOpenTool});

  @override
  State<ToolsLens> createState() => _ToolsLensState();
}

class _ToolsLensState extends State<ToolsLens> {
  final TextEditingController _controller = TextEditingController();
  QuickDecodeResult? _result;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _run() {
    final text = _controller.text;
    if (text.trim().isEmpty) {
      setState(() => _result = null);
      return;
    }
    final validate = context.read<AppSettings>().validateChecksum;
    setState(() {
      _result = quickDecodeNmea(text, context.l10n, validateChecksum: validate);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MiniHeader(title: l10n.tabTools),
        SizedBox(
          height: 30,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            children: [
              for (final tool in DecoderTool.values)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: HoverTooltip(
                    message: tool.title(l10n),
                    child: IconButton(
                      key: ValueKey('mini-tool-${tool.name}'),
                      icon: Icon(tool.icon, size: 16),
                      tooltip: '',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      color: scheme.onSurfaceVariant,
                      onPressed: () => widget.onOpenTool(tool),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
          child: TextField(
            key: const ValueKey('mini-quick-decode'),
            controller: _controller,
            onChanged: (_) => _run(),
            onSubmitted: (_) => _run(),
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              isDense: true,
              hintText: l10n.miniQuickDecodeHint,
              hintStyle: const TextStyle(fontSize: 12),
              prefixIcon: const Icon(Icons.code, size: 15),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 30,
                minHeight: 30,
              ),
              suffixIcon: IconButton(
                icon: const Icon(Icons.arrow_forward, size: 15),
                tooltip: '',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: _run,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 9,
              ),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Expanded(child: _buildResult(context, result)),
      ],
    );
  }

  Widget _buildResult(BuildContext context, QuickDecodeResult? result) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    if (result == null) return const SizedBox.shrink();
    final error = switch (result.status) {
      QuickDecodeStatus.invalidChecksum => l10n.decoderInvalidChecksum,
      QuickDecodeStatus.parseError => l10n.miniDecodeInvalid,
      QuickDecodeStatus.fragment => l10n.miniDecodeFragment,
      _ => null,
    };
    if (error != null) {
      return MiniMessage(error, icon: Icons.error_outline);
    }
    final fields = result.fields;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
      itemCount: fields.length,
      itemBuilder: (context, index) {
        final field = fields[index];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 1.5),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${field.$1}  ',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextSpan(
                  text: field.$2,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5),
          ),
        );
      },
    );
  }
}

class EditorLens extends StatelessWidget {
  final MiniRuntime runtime;
  final ValueChanged<int> onPickType;
  final VoidCallback onOpenEditor;

  const EditorLens({
    super.key,
    required this.runtime,
    required this.onPickType,
    required this.onOpenEditor,
  });

  static const List<int> _types = [1, 5, 12, 6, 21];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MiniHeader(
          title: l10n.tabEditor,
          trailing: MiniActionButton(
            label: l10n.miniEditorOpen,
            icon: Icons.open_in_new,
            onPressed: onOpenEditor,
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.miniEditorPickType,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final type in _types)
                      ActionChip(
                        key: ValueKey('mini-editor-type-$type'),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        label: Text(
                          editorMessageTypeLabel(type, l10n),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        onPressed: () => onPickType(type),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class DocsLens extends StatefulWidget {
  final MiniRuntime runtime;
  final ValueChanged<int> onOpenChapter;

  const DocsLens({
    super.key,
    required this.runtime,
    required this.onOpenChapter,
  });

  @override
  State<DocsLens> createState() => _DocsLensState();
}

class _DocsLensState extends State<DocsLens> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final chapters = documentationChapters(l10n);
    final folded = foldForSearch(_query);
    final matches = <({int index, DocumentationChapter chapter})>[];
    for (var i = 0; i < chapters.length; i++) {
      final chapter = chapters[i];
      if (folded.isEmpty ||
          foldForSearch(chapter.title).contains(folded) ||
          chapter.keywords.any((k) => foldForSearch(k).contains(folded))) {
        matches.add((index: i, chapter: chapter));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MiniHeader(title: l10n.tabDocs),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
          child: TextField(
            key: const ValueKey('mini-docs-search'),
            controller: _controller,
            onChanged: (v) => setState(() => _query = v),
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              isDense: true,
              hintText: l10n.docSearchChapters,
              hintStyle: const TextStyle(fontSize: 12),
              prefixIcon: const Icon(Icons.search, size: 15),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 30,
                minHeight: 30,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 9,
              ),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        Expanded(
          child: matches.isEmpty
              ? MiniMessage(
                  l10n.miniDocsNoMatch,
                  icon: Icons.menu_book_outlined,
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 4),
                  itemCount: matches.length,
                  itemBuilder: (context, row) {
                    final match = matches[row];
                    return InkWell(
                      key: ValueKey('mini-doc-${match.index}'),
                      onTap: () => widget.onOpenChapter(match.index),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              match.chapter.icon,
                              size: 15,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                match.chapter.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
