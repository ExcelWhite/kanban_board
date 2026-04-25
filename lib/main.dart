import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:kanban_board/screens/kanban_screen.dart';
import 'api/task_api_service.dart';
import 'state/kanban_bloc.dart';
import 'state/kanban_event.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }
  
  await dotenv.load(fileName: 'assets/.env');
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => KanbanBloc(apiService: TaskApiService())
        ..add(const LoadBoard()),
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: KanbanScreen()
      ),
    );
  }
}