import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../common/dash_card.dart';
import '../data/sample_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../common/ime_safe_text.dart';

/// 처음 한 번만 보는 로그인. 로그인 상태는 노트북에 저장돼서 다음부터는 안 뜬다.
/// 계정은 Supabase 대시보드에서 직접 만들고, 새 가입은 막아 둔다.
class LoginCard extends StatefulWidget {
  const LoginCard({super.key});

  @override
  State<LoginCard> createState() => _LoginCardState();
}

class _LoginCardState extends State<LoginCard> {
  final _email = ImeSafeTextController();
  final _password = ImeSafeTextController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SampleData.instance.signIn(_email.text, _password.text);
    } on AuthException catch (e) {
      _error = e.message == 'Invalid login credentials'
          ? '이메일이나 비밀번호가 틀렸어'
          : e.message;
    } catch (e) {
      _error = '연결 실패: $e';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    InputDecoration deco(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: JbText.caption.copyWith(color: c.textMuted),
      isDense: true,
      contentPadding: const EdgeInsets.all(JbSpace.m),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(JbRadius.button),
        borderSide: BorderSide(color: c.divider),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(JbRadius.button),
        borderSide: BorderSide(color: c.accent),
      ),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: DashCard(
          title: '로그인',
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Supabase에서 만든 계정으로 한 번만 로그인하면 돼.',
                  style: JbText.caption.copyWith(color: c.textMuted),
                ),
                const SizedBox(height: JbSpace.l),
                TextField(
                  controller: _email,
                  autofocus: true,
                  style: JbText.body,
                  cursorColor: c.accent,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: deco('이메일'),
                ),
                const SizedBox(height: JbSpace.s),
                TextField(
                  controller: _password,
                  obscureText: true,
                  style: JbText.body,
                  cursorColor: c.accent,
                  autofillHints: const [AutofillHints.password],
                  decoration: deco('비밀번호'),
                  onSubmitted: (_) => _submit(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: JbSpace.s),
                  Text(
                    _error!,
                    style: JbText.caption.copyWith(color: c.warning),
                  ),
                ],
                const SizedBox(height: JbSpace.l),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: c.accent,
                    foregroundColor: c.background,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(JbRadius.button),
                    ),
                  ),
                  child: Text(_busy ? '로그인 중…' : '로그인'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
