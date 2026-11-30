import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../share/share_service.dart';
import '../theme.dart';
import '../widgets/raised_card.dart';
import 'home_screen.dart';

/// A list someone shared with a link. Read-only, works without signing in.
class SharedListScreen extends StatefulWidget {
  const SharedListScreen({super.key, required this.token});
  final String token;

  @override
  State<SharedListScreen> createState() => _SharedListScreenState();
}

class _SharedListScreenState extends State<SharedListScreen> {
  Future<SharedList?>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.shareOf(context)!.open(widget.token);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'ORDO',
          style: t.labelLarge?.copyWith(
            color: OrdoColors.accent,
            letterSpacing: 4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const HomeScreen()),
            ),
            child: const Text('Make your own'),
          ),
        ],
      ),
      body: FutureBuilder<SharedList?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data;
          if (snap.hasError || list == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  snap.hasError
                      ? "Couldn't load this list. Check your connection and try again."
                      : 'This link no longer works. The owner may have stopped sharing the list.',
                  textAlign: TextAlign.center,
                  style: t.bodyLarge,
                ),
              ),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(list.title, style: t.headlineMedium),
                        const SizedBox(height: 6),
                        Text(
                          '${list.items.length} ranked · shared with Ordo',
                          style: t.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  for (var i = 0; i < list.items.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: RaisedCard(
                        radius: 20,
                        highlighted: i == 0,
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 44,
                              child: Text(
                                '${i + 1}',
                                style: t.headlineMedium?.copyWith(
                                  fontSize: 26,
                                  color: i < 3
                                      ? OrdoColors.accent
                                      : OrdoColors.textMuted,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    list.items[i].name,
                                    style: t.titleMedium,
                                  ),
                                  if (list.items[i].note.isNotEmpty)
                                    Text(
                                      list.items[i].note,
                                      style: t.bodyMedium,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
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
