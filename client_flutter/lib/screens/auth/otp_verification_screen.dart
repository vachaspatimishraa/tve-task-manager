import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';
import '../../widgets/brand_widgets.dart';

class OtpVerificationScreen extends StatefulWidget {
  final OtpSessionState session;

  const OtpVerificationScreen({super.key, required this.session});

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _emailOtpCtrl = TextEditingController();
  late bool _emailVerified;
  String? _sandboxEmail;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailVerified = widget.session.emailVerified;
    _sandboxEmail = widget.session.sandboxEmailOtp;
  }

  @override
  void dispose() {
    _emailOtpCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _emailOtpCtrl.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Please enter the 6-digit email OTP.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await context.read<AppState>().verifySignupOtp(
        userId: widget.session.userId,
        currentEmail: widget.session.email,
        emailCode: code,
      );
      if (!mounted) return;
      setState(() => _emailVerified = result.emailVerified);
      if (result.emailVerified) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _error = null);
    try {
      final code = await context.read<AppState>().resendSignupOtp(widget.session.userId);
      if (!mounted) return;
      setState(() => _sandboxEmail = code);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('New email OTP sent.')),
      );
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('Verify Email OTP')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Email Verification',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Enter the 6-digit verification code sent to ${widget.session.email} to activate your Vinay Enterprises ID.',
                      style: TextStyle(color: p.textMuted, fontSize: 13),
                    ),
                    if (_sandboxEmail != null) ...[
                      const SizedBox(height: 14),
                      NoticeBanner(
                        message: 'Dev Verification Code: $_sandboxEmail',
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      NoticeBanner(message: _error!, isError: true),
                    ],
                    const SizedBox(height: 18),
                    TextField(
                      controller: _emailOtpCtrl,
                      enabled: !_emailVerified && !_loading,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        labelText: '6-Digit Email OTP',
                        prefixIcon: Icon(Icons.mark_email_read_outlined),
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _loading ? null : _verify,
                      child: const Text('Verify Email & Complete Registration'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _loading ? null : _resend,
                      child: const Text('Resend Email OTP'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
