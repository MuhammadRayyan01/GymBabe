import 'package:flutter/material.dart';
import '../services/api_service.dart';

class LoginPage extends StatefulWidget {
  final VoidCallback onSignedIn;
  const LoginPage({super.key, required this.onSignedIn});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _base = TextEditingController();
  final _name = TextEditingController();
  final _gym = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ApiService.instance.baseUrl.then((value) => _base.text = value);
  }

  @override
  void dispose() {
    _base.dispose();
    _name.dispose();
    _gym.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _busy = true; _error = null; });
    try {
      await ApiService.instance.setBaseUrl(_base.text);
      if (_register) {
        await ApiService.instance.register(
          name: _name.text.trim(), email: _email.text.trim(),
          password: _password.text, gymName: _gym.text.trim(),
        );
      } else {
        await ApiService.instance.login(email: _email.text.trim(), password: _password.text);
      }
      if (mounted) widget.onSignedIn();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _decoration(String label) => InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF8F7F2),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const Icon(Icons.fitness_center, size: 40, color: Color(0xFF4A7C59)),
                      const SizedBox(height: 12),
                      Text(_register ? 'Buat akun GymBabe' : 'Masuk ke GymBabe',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _base,
                        decoration: _decoration('Alamat API'),
                        keyboardType: TextInputType.url,
                        validator: (v) => (v == null || Uri.tryParse(v)?.host.isEmpty != false)
                            ? 'Masukkan URL API, misalnya http://192.168.1.5:8000/api'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      if (_register) ...[
                        TextFormField(controller: _name, decoration: _decoration('Nama'), validator: _required),
                        const SizedBox(height: 12),
                        TextFormField(controller: _gym, decoration: _decoration('Nama gym'), validator: _required),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(controller: _email, decoration: _decoration('Email'), keyboardType: TextInputType.emailAddress, validator: _required),
                      const SizedBox(height: 12),
                      TextFormField(controller: _password, decoration: _decoration('Kata sandi'), obscureText: true, validator: (v) => (v == null || v.length < 8) ? 'Minimal 8 karakter' : null),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(_error!, style: const TextStyle(color: Colors.red)),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(_register ? 'Daftar' : 'Masuk'),
                      ),
                      TextButton(
                        onPressed: _busy ? null : () => setState(() { _register = !_register; _error = null; }),
                        child: Text(_register ? 'Sudah punya akun? Masuk' : 'Belum punya akun? Daftar'),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  String? _required(String? value) => (value == null || value.trim().isEmpty) ? 'Wajib diisi' : null;
}
