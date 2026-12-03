import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLockWrapper extends StatefulWidget {
  final Widget child;
  const AppLockWrapper({super.key, required this.child});

  @override
  State<AppLockWrapper> createState() => _AppLockWrapperState();
}

class _AppLockWrapperState extends State<AppLockWrapper> with WidgetsBindingObserver {
  String? _savedPin;
  String _enteredPin = '';
  String _firstEnteredPin = '';
  bool _isSettingUp = false;
  bool _isConfirming = false;
  bool _isAuthenticated = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPinStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      if (_savedPin != null) {
        setState(() {
          _isAuthenticated = false;
          _enteredPin = '';
          _errorMessage = '';
        });
      }
    }
  }

  Future<void> _checkPinStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final pin = prefs.getString('user_app_pin');
    setState(() {
      _savedPin = pin;
      if (pin == null) {
        _isSettingUp = true;
      }
    });
  }

  void _onKeyPress(String val) {
    if (_enteredPin.length < 4) {
      setState(() {
        _enteredPin += val;
        _errorMessage = '';
      });

      if (_enteredPin.length == 4) {
        _handlePinComplete();
      }
    }
  }

  void _onDelete() {
    if (_enteredPin.isNotEmpty) {
      setState(() {
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
        _errorMessage = '';
      });
    }
  }

  Future<void> _handlePinComplete() async {
    final prefs = await SharedPreferences.getInstance();

    if (_isSettingUp) {
      setState(() {
        _firstEnteredPin = _enteredPin;
        _enteredPin = '';
        _isSettingUp = false;
        _isConfirming = true;
      });
    } else if (_isConfirming) {
      if (_enteredPin == _firstEnteredPin) {
        await prefs.setString('user_app_pin', _enteredPin);
        setState(() {
          _savedPin = _enteredPin;
          _isAuthenticated = true;
          _isConfirming = false;
        });
      } else {
        setState(() {
          _errorMessage = 'PINs do not match. Try again.';
          _enteredPin = '';
          _isConfirming = false;
          _isSettingUp = true;
        });
      }
    } else {
      // Verifying existing PIN
      if (_enteredPin == _savedPin) {
        setState(() {
          _isAuthenticated = true;
          _errorMessage = '';
        });
      } else {
        setState(() {
          _errorMessage = 'Incorrect PIN';
          _enteredPin = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isAuthenticated) {
      return widget.child;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    String titleText = 'Enter PIN';
    if (_isSettingUp) titleText = 'Create 4-Digit App PIN';
    if (_isConfirming) titleText = 'Confirm Your PIN';

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF7F9FB),
      body: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.teal.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_rounded, size: 48, color: Colors.teal),
            ),
            const SizedBox(height: 20),
            Text(
              titleText,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            if (_errorMessage.isNotEmpty)
              Text(
                _errorMessage,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.w600),
              )
            else
              Text(
                'Expense Tracker is locked',
                style: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600], fontSize: 13),
              ),
            const SizedBox(height: 25),

            // PIN Dots Indicator
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(4, (index) {
                final filled = index < _enteredPin.length;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: filled ? Colors.teal : Colors.transparent,
                    border: Border.all(
                      color: filled ? Colors.teal : (isDark ? Colors.grey[600]! : Colors.grey[400]!),
                      width: 2,
                    ),
                  ),
                );
              }),
            ),

            const Spacer(),

            // Custom Number Pad for Emulator
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Column(
                children: [
                  for (var row in [
                    ['1', '2', '3'],
                    ['4', '5', '6'],
                    ['7', '8', '9'],
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 15),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: row.map((num) => _buildKey(num, isDark)).toList(),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 15),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        const SizedBox(width: 70, height: 70),
                        _buildKey('0', isDark),
                        SizedBox(
                          width: 70,
                          height: 70,
                          child: IconButton(
                            icon: const Icon(Icons.backspace_outlined, size: 26),
                            onPressed: _onDelete,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildKey(String value, bool isDark) {
    return InkWell(
      borderRadius: BorderRadius.circular(35),
      onTap: () => _onKeyPress(value),
      child: Container(
        width: 70,
        height: 70,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          border: Border.all(
            color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
          ),
        ),
        child: Text(
          value,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}