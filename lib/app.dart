import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'screens/home_shell.dart';
import 'state/app_state.dart';

class AlMulimApp extends StatelessWidget {
  const AlMulimApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.buildLightTheme(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        FlutterQuillLocalizations.delegate,
      ],
      home: Consumer<AppState>(
        builder: (context, appState, _) {
          if (!appState.initialized) {
            return const Scaffold(
              backgroundColor: AppConstants.pureWhite,
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.menu_book_rounded,
                      size: 52,
                      color: AppConstants.primaryColor,
                    ),
                    SizedBox(height: 14),
                    Text(
                      AppConstants.appName,
                      style: TextStyle(
                        fontFamily: AppConstants.fontFamily,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: AppConstants.primaryDark,
                      ),
                    ),
                    SizedBox(height: 18),
                    CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: AppConstants.primaryColor,
                    ),
                  ],
                ),
              ),
            );
          }
          return const HomeShell();
        },
      ),
    );
  }
}
