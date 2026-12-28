import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/log_repository.dart';
import 'data/log_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // If the phone will not hand over storage, the app still opens and says
  // that nothing can be kept, rather than refusing to start.
  LogRepository repository;
  try {
    repository = LogRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = LogRepository.unavailable();
  }
  runApp(WasteLoggerApp(store: LogStore(repository)));
}

class WasteLoggerApp extends StatelessWidget {
  const WasteLoggerApp({required this.store, super.key});

  final LogStore store;

  @override
  Widget build(BuildContext context) {
    return LogScope(
      notifier: store,
      child: MaterialApp(
        title: 'Kitchen waste log',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeScreen(),
      ),
    );
  }
}
