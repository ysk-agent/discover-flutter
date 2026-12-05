import 'package:material_ui/material_ui.dart';

import 'data/store.dart';
import 'features/pages.dart';

void main() {
  runApp(const DiscoverApp());
}

class DiscoverApp extends StatefulWidget {
  const DiscoverApp({super.key});

  @override
  State<DiscoverApp> createState() => _DiscoverAppState();
}

class _DiscoverAppState extends State<DiscoverApp> {
  final _state = AppState();

  @override
  void initState() {
    super.initState();
    _state.init();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Discover',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0E7C66)),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0E7C66),
          brightness: Brightness.dark,
        ),
      ),
      home: HomeShell(state: _state),
    );
  }
}

class HomeShell extends StatefulWidget {
  final AppState state;
  const HomeShell({super.key, required this.state});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final pages = [
          ArticleList(
            state: state,
            articles: state.feed,
            emptyText: 'feedが空です',
          ),
          ArticleList(
            state: state,
            articles: state.inbox,
            emptyText: 'Inboxは空です',
          ),
          SourcesPage(state: state),
          HistoryPage(state: state),
          SettingsPage(state: state),
        ];
        return Scaffold(
          appBar: AppBar(
            title: const Text('Discover'),
            actions: [
              if (state.loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: state.loading ? null : state.refresh,
              ),
            ],
          ),
          body: Column(
            children: [
              if (state.error != null)
                MaterialBanner(
                  content: Text(state.error!),
                  actions: [
                    TextButton(
                      onPressed: state.refresh,
                      child: const Text('再試行'),
                    ),
                  ],
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: state.refresh,
                  child: pages[_tab],
                ),
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.dynamic_feed), label: 'Feed'),
              NavigationDestination(icon: Icon(Icons.inbox), label: 'Inbox'),
              NavigationDestination(
                  icon: Icon(Icons.rss_feed), label: 'Sources'),
              NavigationDestination(
                  icon: Icon(Icons.history), label: 'History'),
              NavigationDestination(
                  icon: Icon(Icons.settings), label: 'Settings'),
            ],
          ),
        );
      },
    );
  }
}
