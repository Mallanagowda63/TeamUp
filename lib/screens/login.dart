import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api.dart';
import '../onboarding.dart';
import '../theme.dart';
import '../widgets.dart';

// TEST LOGIN: in debug builds only, any number works with the code 123456.
// Release builds (Play Store) never use this, because kDebugMode is false there.
const _testPassword = String.fromEnvironment('TEST_LOGIN_PASSWORD');
const _testLogin = kDebugMode && _testPassword != '';
const _testCode = '123456';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final phone = TextEditingController();
  final code = TextEditingController();
  bool codeSent = false;

  /// First they say who they are, then they enter their number.
  bool chosen = false;
  JoinAs? joinAs;

  static const choices = [
    (JoinAs.solo, 'Solo founder', 'Find like-minded people to build with', Icons.lightbulb_outline),
    (JoinAs.founder, 'Founder', 'I have a startup and need more people', Icons.rocket_launch_outlined),
    (JoinAs.builder, 'Builder', 'I want to join a startup', Icons.handyman_outlined),
    (JoinAs.student, 'Student', 'I want to learn by building', Icons.school_outlined),
  ];

  Future<void> choose(JoinAs? choice) async {
    await saveJoinAs(choice);
    if (!mounted) return;
    setState(() {
      joinAs = choice;
      chosen = true;
    });
  }

  @override
  void dispose() {
    phone.dispose();
    code.dispose();
    super.dispose();
  }

  String get fullPhone => '+91${phone.text}';

  Future<void> sendCode() async {
    if (phone.text.length != 10) return showMessage(context, 'Enter your 10-digit mobile number.');
    if (!_testLogin) await supabase.auth.signInWithOtp(phone: fullPhone);
    if (mounted) setState(() => codeSent = true);
  }

  /// Signs in to a separate test account for this number, creating it the first time.
  Future<void> testVerify() async {
    if (code.text.trim() != _testCode) throw const AuthException('Wrong code.');
    final email = '91${phone.text}@teamup-test.invalid';
    try {
      await supabase.auth.signInWithPassword(email: email, password: _testPassword);
    } on AuthException catch (error) {
      if (error.code != 'invalid_credentials') rethrow;
      final result = await supabase.auth.signUp(email: email, password: _testPassword);
      if (result.session == null) {
        throw const AuthException('Test login: turn off "Confirm email" in Supabase first.');
      }
    }
  }

  Future<void> verify() async {
    if (_testLogin) return testVerify();
    await supabase.auth.verifyOTP(phone: fullPhone, token: code.text.trim(), type: OtpType.sms);
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: night,
      body: LayoutBuilder(
        builder: (context, size) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: size.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Image.asset(
                          'assets/images/hero.png',
                          height: chosen ? null : 150,
                          semanticLabel: 'Six people joined by one unbroken line',
                        ),
                        Text(
                          'Find the people\nyour idea is missing.',
                          style: heading(chosen ? 34 : 28, rice),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Meet co-founders and early teammates across India.',
                          style: TextStyle(color: rice, fontSize: 16, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  decoration: const BoxDecoration(
                    color: mist,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: !chosen
                          ? whoForm()
                          : codeSent
                          ? codeForm()
                          : phoneForm(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> whoForm() => [
    Text('Who are you?', style: heading(24)),
    const SizedBox(height: 12),
    for (final (choice, title, text, icon) in choices)
      AnswerCard(
        title: title,
        text: text,
        icon: icon,
        selected: joinAs == choice,
        onTap: () => choose(choice),
      ),
    TextButton(onPressed: () => choose(null), child: const Text('I already have an account')),
  ];

  List<Widget> phoneForm() => [
    Row(
      children: [
        Expanded(
          child: Text(
            joinAs == null
                ? 'Welcome back'
                : 'Joining as ${choices.firstWhere((choice) => choice.$1 == joinAs).$2.toLowerCase()}',
            style: heading(19),
          ),
        ),
        TextButton(onPressed: () => setState(() => chosen = false), child: const Text('Change')),
      ],
    ),
    const SizedBox(height: 8),
    TextField(
      controller: phone,
      keyboardType: TextInputType.phone,
      scrollPadding: const EdgeInsets.only(bottom: 150), // keep the button above the keyboard
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
      decoration: const InputDecoration(labelText: 'Mobile number', prefixText: '+91 '),
    ),
    const SizedBox(height: 14),
    AsyncButton(key: const ValueKey('send'), label: 'Send OTP', onPressed: sendCode),
  ];

  List<Widget> codeForm() => [
    Text(
      _testLogin ? 'Test mode: enter $_testCode' : 'Enter the code sent to $fullPhone',
      style: heading(18),
    ),
    const SizedBox(height: 14),
    TextField(
      controller: code,
      autofocus: true,
      keyboardType: TextInputType.number,
      scrollPadding: const EdgeInsets.only(bottom: 150), // keep the button above the keyboard
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
      style: const TextStyle(fontSize: 22, letterSpacing: 8),
      decoration: const InputDecoration(labelText: '6-digit code'),
    ),
    const SizedBox(height: 14),
    AsyncButton(key: const ValueKey('verify'), label: 'Verify', onPressed: verify),
    TextButton(
      onPressed: () => setState(() {
        codeSent = false;
        code.clear();
      }),
      child: const Text('Change number or resend'),
    ),
  ];
}
