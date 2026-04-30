import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../features/auth/presentation/login_screen.dart';
import '../features/home/presentation/home_screen.dart';

class FocusBloomApp extends StatelessWidget {
  const FocusBloomApp({super.key, this.authStateChanges, this.signedInHome});

  final Stream<User?>? authStateChanges;
  final Widget? signedInHome;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FocusBloom',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: AuthSessionGate(
        authStateChanges:
            authStateChanges ?? FirebaseAuth.instance.authStateChanges(),
        signedInHome: signedInHome ?? const HomeScreen(),
      ),
    );
  }
}

class AuthSessionGate extends StatelessWidget {
  const AuthSessionGate({
    super.key,
    required this.authStateChanges,
    required this.signedInHome,
  });

  final Stream<User?> authStateChanges;
  final Widget signedInHome;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.data != null) {
          return signedInHome;
        }

        return const LoginScreen();
      },
    );
  }
}
