import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../app_scope.dart';
import '../data/database.dart';
import '../share/exporter.dart';
import '../theme.dart';
import 'account_screen.dart';

/// Share a link to a list, or export it as text, CSV or an image.
Future<void> showShareSheet(BuildContext context, RankList list) async {
  final repo = AppScope.of(context);
  final ranked = await repo.rankedItems(list.id);
  final items = [for (final i in ranked) (name: i.name, note: i.note)];
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: OrdoColors.surfaceHigh,
    isScrollControlled: true,
    builder: (_) => _ShareSheet(list: list, items: items, hostContext: context),
  );
}

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({
    required this.list,
    required this.items,
    required this.hostContext,
  });
  final RankList list;
  final List<({String name, String note})> items;
  final BuildContext hostContext;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  String? _link;
  bool _loadingLink = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final share = AppScope.shareOf(context);
    if (share != null &&
        AppScope.syncOf(context).user != null &&
        _link == null) {
      share
          .currentLink(widget.list.id)
          .then((l) {
            if (mounted) setState(() => _link = l);
          })
          .catchError((_) {});
    }
  }

  void _toast(String text) =>
      ScaffoldMessenger.of(widget.hostContext)
          .showSnackBar(SnackBar(content: Text(text)));

  Future<void> _createLink() async {
    final share = AppScope.shareOf(context)!;
    final sync = AppScope.syncOf(context);
    setState(() {
      _loadingLink = true;
      _error = null;
    });
    try {
      await sync.syncNow(); // the list must exist in the cloud first
      final link = await share.createLink(widget.list.id);
      await Clipboard.setData(ClipboardData(text: link));
      if (mounted) setState(() => _link = link);
      _toast('Link copied');
    } catch (_) {
      if (mounted) {
        setState(() => _error = "Couldn't make a link. Check your connection.");
      }
    } finally {
      if (mounted) setState(() => _loadingLink = false);
    }
  }

  Future<void> _stopSharing() async {
    try {
      await AppScope.shareOf(context)!.revoke(widget.list.id);
      if (mounted) setState(() => _link = null);
      _toast('Link turned off');
    } catch (_) {
      if (mounted) {
        setState(() => _error = "Couldn't turn off the link. Try again.");
      }
    }
  }

  Future<void> _shareFile(Uint8List bytes, String mime, String ext) async {
    final name = Exporter.fileName(widget.list.title, ext);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mime, name: name)],
        fileNameOverrides: [name],
        subject: widget.list.title,
      ),
    );
  }

  Future<void> _exportText() async {
    final text = Exporter.toText(widget.list.title, widget.items);
    await Clipboard.setData(ClipboardData(text: text));
    _toast('List copied as text');
    await SharePlus.instance.share(
      ShareParams(text: text, subject: widget.list.title),
    );
  }

  Future<void> _exportCsv() => _shareFile(
    Uint8List.fromList(Exporter.toCsv(widget.items).codeUnits),
    'text/csv',
    'csv',
  );

  Future<void> _exportImage() async {
    final navigator = Navigator.of(context);
    final bytes = await showDialog<Uint8List>(
      context: context,
      builder: (_) =>
          _ImagePreview(title: widget.list.title, items: widget.items),
    );
    if (bytes == null) return;
    navigator.pop();
    await _shareFile(bytes, 'image/png', 'png');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final share = AppScope.shareOf(context);
    final signedIn = AppScope.syncOf(context).user != null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Share "${widget.list.title}"', style: t.titleLarge),
            const SizedBox(height: 16),
            if (share != null) ...[
              Text(
                'READ-ONLY LINK',
                style: t.labelLarge?.copyWith(
                  color: OrdoColors.textMuted,
                  letterSpacing: 2,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 8),
              if (!signedIn)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.link),
                  title: const Text('Sign in to share a link'),
                  subtitle: const Text(
                    'Anyone with the link can view the ranking',
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.of(widget.hostContext).push(
                      MaterialPageRoute(builder: (_) => const AccountScreen()),
                    );
                  },
                )
              else if (_link == null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: _loadingLink
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.link),
                  title: const Text('Create and copy a link'),
                  subtitle: const Text(
                    'Anyone with the link can view the ranking',
                  ),
                  onTap: _loadingLink ? null : _createLink,
                )
              else ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.copy_rounded),
                  title: const Text('Copy link'),
                  subtitle: Text(
                    _link!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: _link!));
                    _toast('Link copied');
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.link_off, color: OrdoColors.danger),
                  title: const Text(
                    'Stop sharing',
                    style: TextStyle(color: OrdoColors.danger),
                  ),
                  onTap: _stopSharing,
                ),
              ],
              if (_error != null)
                Text(
                  _error!,
                  style: t.bodyMedium?.copyWith(color: OrdoColors.danger),
                ),
              const SizedBox(height: 12),
            ],
            Text(
              'EXPORT',
              style: t.labelLarge?.copyWith(
                color: OrdoColors.textMuted,
                letterSpacing: 2,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.image_outlined),
              title: const Text('Image'),
              onTap: widget.items.isEmpty ? null : _exportImage,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.notes_rounded),
              title: const Text('Text'),
              onTap: widget.items.isEmpty ? null : _exportText,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.table_chart_outlined),
              title: const Text('CSV for spreadsheets'),
              onTap: widget.items.isEmpty ? null : _exportCsv,
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the image that will be exported and returns its PNG bytes.
class _ImagePreview extends StatefulWidget {
  const _ImagePreview({required this.title, required this.items});
  final String title;
  final List<({String name, String note})> items;

  @override
  State<_ImagePreview> createState() => _ImagePreviewState();
}

class _ImagePreviewState extends State<_ImagePreview> {
  final _key = GlobalKey();
  static const _maxItems = 10;

  Future<void> _save() async {
    final boundary =
        _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (mounted) Navigator.of(context).pop(data!.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final shown = widget.items.take(_maxItems).toList();
    final extra = widget.items.length - shown.length;
    return Dialog(
      backgroundColor: OrdoColors.background,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RepaintBoundary(
                key: _key,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [OrdoColors.surfaceHigh, OrdoColors.background],
                    ),
                    border: Border.all(color: OrdoColors.outline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ORDO',
                        style: t.labelLarge?.copyWith(
                          color: OrdoColors.accent,
                          letterSpacing: 4,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.title,
                        style: t.headlineMedium?.copyWith(fontSize: 26),
                      ),
                      const SizedBox(height: 18),
                      for (var i = 0; i < shown.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 36,
                                child: Text(
                                  '${i + 1}',
                                  style: t.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: i < 3
                                        ? OrdoColors.accent
                                        : OrdoColors.textMuted,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  shown[i].name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.titleMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (extra > 0) Text('+ $extra more', style: t.bodyMedium),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _save, child: const Text('Save image')),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
