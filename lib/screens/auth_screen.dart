import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/store.dart';
import '../strings.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _submit(bool signUp) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = Supabase.instance.client.auth;
    try {
      if (signUp) {
        final res = await auth.signUp(
            email: _email.text.trim(), password: _password.text);
        if (res.session == null && mounted) {
          setState(() => _error = tr(context, 'check_email'));
        }
      } else {
        await auth.signInWithPassword(
            email: _email.text.trim(), password: _password.text);
      }
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              Icon(Icons.auto_stories,
                  size: 72, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 12),
              Text(tr(context, 'app_title'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 24),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                    labelText: tr(context, 'email'),
                    border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: InputDecoration(
                    labelText: tr(context, 'password'),
                    border: const OutlineInputBorder()),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : () => _submit(false),
                child: Text(tr(context, 'sign_in')),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _submit(true),
                child: Text(tr(context, 'sign_up')),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => store.setLocalOnly(true),
                child: Text(tr(context, 'use_offline')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
