import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLockWrapper extends StatefulWidget {
  final Widget child;

  const AppLockWrapper({super.key, required this.child});

  @override
  State<AppLockWrapper> createState() => _AppLockWrapperState();
}

class _AppLockWrapperState extends State<AppLockWrapper>
    with WidgetsBindingObserver {
  // Keeps the session unlocked across theme/widget rebuilds
  static bool _sessionUnlocked = false;
  static const Duration _lockGracePeriod = Duration(seconds: 30);

  // Common SharedPreferences keys used for PIN lock
  static const List<String> _pinKeys = [
    'app_pin',
    'pin_code',
    'user_pin',
    'rupeeflow_pin',
  ];
  static const List<String> _lockEnabledKeys = [
    'app_lock_enabled',
    'pin_enabled',
    'is_pin_enabled',
  ];

  final TextEditingController _pinController = TextEditingController();
  bool _isChecking = true;
  bool _isLockEnabled = false;
  String? _savedPin;
  String? _errorText;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadLockState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      if (_pausedAt != null &&
          DateTime.now().difference(_pausedAt!) > _lockGracePeriod) {
        if (mounted && _isLockEnabled) {
          setState(() {
            _sessionUnlocked = false;
            _pinController.clear();
            _errorText = null;
          });
        }
      }
      _pausedAt = null;
    }
  }

  Future<void> _loadLockState() async {
    if (kIsWeb) {
      if (mounted) {
        setState(() {
          _isLockEnabled = false;
          _isChecking = false;
        });
      }
      return;
    }

    final prefs = await SharedPreferences.getInstance();

    String? foundPin;
    for (final key in _pinKeys) {
      final val = prefs.getString(key);
      if (val != null && val.isNotEmpty) {
        foundPin = val;
        break;
      }
    }

    bool enabledFlag = false;
    for (final key in _lockEnabledKeys) {
      if (prefs.getBool(key) == true) {
        enabledFlag = true;
        break;
      }
    }

    if (!mounted) return;
    setState(() {
      _savedPin = foundPin;
      _isLockEnabled =
          (foundPin != null && foundPin.isNotEmpty) || enabledFlag;
      _isChecking = false;
    });
  }

  void _verifyPin() {
    final entered = _pinController.text.trim();
    if (entered.isEmpty) {
      setState(() => _errorText = 'Please enter your PIN');
      return;
    }

    if (_savedPin == null || entered == _savedPin) {
      setState(() {
        _sessionUnlocked = true;
        _errorText = null;
        _pinController.clear();
      });
    } else {
      setState(() {
        _errorText = 'Incorrect PIN. Try again.';
        _pinController.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_isLockEnabled || _sessionUnlocked) {
      return widget.child;
    }

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 56,
                      color: Colors.teal,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'App Locked',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Enter your PIN to unlock RupeeFlow',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _pinController,
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      maxLength: 6,
                      textAlign: TextAlign.center,
                      onSubmitted: (_) => _verifyPin(),
                      decoration: InputDecoration(
                        labelText: 'PIN',
                        errorText: _errorText,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _verifyPin,
                        child: const Text('Unlock'),
                      ),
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