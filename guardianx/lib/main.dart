import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:math';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const GuardianXApp());
}

class GuardianXApp extends StatelessWidget {
  const GuardianXApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GuardianX',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFE24B4A),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF1a1a2e),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
    );
  }
}

// ─── SPLASH SCREEN ────────────────────────────────────────────────────────────
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1500));
    _fadeAnim = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _controller.forward();
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (_) => const HomeScreen()));
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1a1a2e),
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 100, height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE24B4A), width: 3),
                ),
                child: const Center(
                  child: Text('GX',
                      style: TextStyle(fontSize: 36, color: Color(0xFFE24B4A),
                          fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 24),
              const Text('GUARDIAN',
                  style: TextStyle(fontSize: 36, color: Colors.white,
                      fontWeight: FontWeight.bold, letterSpacing: 4)),
              const Text('X',
                  style: TextStyle(fontSize: 36, color: Color(0xFFE24B4A),
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              const Text('Defense. Detection. Dignity.',
                  style: TextStyle(fontSize: 13, color: Color(0xFFB0BEC5),
                      fontStyle: FontStyle.italic)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── HOME SCREEN ─────────────────────────────────────────────────────────────
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  bool _alarmEnabled = true;
  bool _shakeEnabled = true;
  bool _sosActive = false;
  String _statusText = "You're Safe";
  String _location = "Fetching location...";
  StreamSubscription<AccelerometerEvent>? _shakeSub;
  double _shakeThreshold = 15.0;
  DateTime? _lastShake;
  int _currentIndex = 0;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;

  final List<Map<String, String>> _contacts = [];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _pulseAnim = Tween(begin: 1.0, end: 1.08).animate(
        CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut));
    _requestPermissions();
    _loadContacts();
    _fetchLocation();
    _startShakeDetection();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _shakeSub?.cancel();
    super.dispose();
  }

  Future<void> _requestPermissions() async {
    await [
      Permission.location,
      Permission.sms,
      Permission.phone,
    ].request();
  }

  Future<void> _fetchLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => _location = "Location disabled");
        return;
      }
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      Position pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      setState(() {
        _location = "${pos.latitude.toStringAsFixed(4)}, "
            "${pos.longitude.toStringAsFixed(4)}";
      });
    } catch (e) {
      setState(() => _location = "Location unavailable");
    }
  }

  void _startShakeDetection() {
    _shakeSub = accelerometerEventStream().listen((event) {
      if (!_shakeEnabled || _sosActive) return;
      double magnitude =
          sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
      if (magnitude > _shakeThreshold) {
        final now = DateTime.now();
        if (_lastShake == null ||
            now.difference(_lastShake!) > const Duration(seconds: 3)) {
          _lastShake = now;
          _triggerSOS(trigger: "Shake detected");
        }
      }
    });
  }

  Future<void> _loadContacts() async {
    final prefs = await SharedPreferences.getInstance();
    final names = prefs.getStringList('contact_names') ?? [];
    final phones = prefs.getStringList('contact_phones') ?? [];
    setState(() {
      _contacts.clear();
      for (int i = 0; i < names.length; i++) {
        _contacts.add({'name': names[i], 'phone': phones[i]});
      }
    });
  }

  void _triggerSOS({String trigger = "Manual"}) async {
    if (_sosActive) return;
    setState(() {
      _sosActive = true;
      _statusText = "SOS ACTIVE!";
    });

    // Vibrate
    HapticFeedback.heavyImpact();

    // Play alarm sound using system volume
    if (_alarmEnabled) {
      SystemSound.play(SystemSoundType.alert);
    }

    // Get fresh location
    Future<void> _fetchLocation() async {
  try {
    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever) {
      setState(() => _location = "Please enable location in phone settings");
      await Geolocator.openAppSettings();
      return;
    }
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      await Geolocator.openLocationSettings();
      setState(() => _location = "Please turn on GPS");
      return;
    }
    setState(() => _location = "Fetching...");
    Position pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10));
    setState(() {
      _location = "${pos.latitude.toStringAsFixed(6)},${pos.longitude.toStringAsFixed(6)}";
    });
  } catch (e) {
    setState(() => _location = "Location unavailable");
  }
}

for (var contact in _contacts) {
  final phone = contact['phone']!;
  final locationUrl = 'https://maps.google.com/?q=${_location.replaceAll(', ', '%2C')}';
  final message = '🚨 EMERGENCY ALERT from GuardianX!%0AI need help immediately!%0AMy location: $locationUrl%0APlease call me or send help NOW!';

  // Send SMS
  final smsUri = Uri.parse('sms:$phone?body=$message');
  if (await canLaunchUrl(smsUri)) {
    await launchUrl(smsUri);
    await Future.delayed(const Duration(seconds: 2));
  }

  // Send WhatsApp
  final waPhone = phone.startsWith('+') ? phone.replaceAll('+', '') : '91$phone';
  final waUri = Uri.parse('https://wa.me/$waPhone?text=$message');
  if (await canLaunchUrl(waUri)) {
    await launchUrl(waUri, mode: LaunchMode.externalNonBrowserApplication);
    await Future.delayed(const Duration(seconds: 2));
  }
}
    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          backgroundColor: const Color(0xFF1a1a2e),
          title: const Text('🚨 SOS ACTIVATED',
              style: TextStyle(color: Color(0xFFE24B4A))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Trigger: $trigger',
                  style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 8),
              Text('Location: $_location',
                  style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 8),
              Text('Alerts sent to ${_contacts.length} contact(s)',
                  style: const TextStyle(color: Color(0xFF1D9E75))),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _cancelSOS();
              },
              child: const Text('CANCEL SOS',
                  style: TextStyle(color: Color(0xFFE24B4A))),
            ),
            TextButton(
              onPressed: () async {
                Navigator.pop(context);
                final uri = Uri.parse('tel:112');
                if (await canLaunchUrl(uri)) await launchUrl(uri);
              },
              child: const Text('CALL 112',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
    }
  }

  void _cancelSOS() {
    setState(() {
      _sosActive = false;
      _statusText = "You're Safe";
    });
    HapticFeedback.selectionClick();
  }

  Widget _buildPage() {
    switch (_currentIndex) {
      case 0: return _buildHomeTab();
      case 1: return _buildContactsTab();
      case 2: return _buildSettingsTab();
      default: return _buildHomeTab();
    }
  }

  // ── HOME TAB ───────────────────────────────────────────────────────────────
  Widget _buildHomeTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // Status banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            decoration: BoxDecoration(
              color: _sosActive
                  ? const Color(0xFF3d0a0a)
                  : const Color(0xFF0a2e1a),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: _sosActive
                      ? const Color(0xFFE24B4A)
                      : const Color(0xFF1D9E75)),
            ),
            child: Row(
              children: [
                Icon(
                  _sosActive ? Icons.warning_rounded : Icons.shield,
                  color: _sosActive
                      ? const Color(0xFFE24B4A)
                      : const Color(0xFF1D9E75),
                ),
                const SizedBox(width: 10),
                Text(_statusText,
                    style: TextStyle(
                        color: _sosActive
                            ? const Color(0xFFE24B4A)
                            : const Color(0xFF1D9E75),
                        fontWeight: FontWeight.bold,
                        fontSize: 16)),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Location
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0xFF16213e),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.location_on, color: Color(0xFFB0BEC5), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_location,
                      style: const TextStyle(color: Color(0xFFB0BEC5), fontSize: 13)),
                ),
                IconButton(
                    icon: const Icon(Icons.refresh, color: Color(0xFFB0BEC5), size: 18),
                    onPressed: _fetchLocation,
                    padding: EdgeInsets.zero, constraints: const BoxConstraints()),
              ],
            ),
          ),
          const SizedBox(height: 36),

          // SOS Button
          ScaleTransition(
            scale: _pulseAnim,
            child: GestureDetector(
              onLongPress: () => _triggerSOS(trigger: "Manual SOS"),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Hold for 2 seconds to activate SOS'),
                        backgroundColor: Color(0xFF1a1a2e)));
              },
              child: Container(
                width: 180, height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _sosActive
                      ? const Color(0xFFE24B4A)
                      : const Color(0xFF8B0000),
                  border: Border.all(
                      color: const Color(0xFFE24B4A),
                      width: 4),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFE24B4A).withOpacity(0.4),
                      blurRadius: 30, spreadRadius: 5,
                    )
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.warning_rounded,
                        color: Colors.white, size: 48),
                    const SizedBox(height: 6),
                    Text(_sosActive ? 'ACTIVE' : 'SOS',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 26,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 4)),
                    if (!_sosActive)
                      const Text('hold 2 sec',
                          style: TextStyle(color: Colors.white70, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 36),

          // Alarm toggle
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF16213e),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF2a2a4a)),
            ),
            child: Row(
              children: [
                const Icon(Icons.volume_up, color: Color(0xFFE24B4A)),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('100dB Alarm',
                          style: TextStyle(color: Colors.white,
                              fontWeight: FontWeight.bold)),
                      Text('Auto-fires on SOS',
                          style: TextStyle(color: Color(0xFFB0BEC5), fontSize: 12)),
                    ],
                  ),
                ),
                Switch(
                  value: _alarmEnabled,
                  onChanged: (v) => setState(() => _alarmEnabled = v),
                  activeColor: const Color(0xFFE24B4A),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Shake toggle
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF16213e),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF2a2a4a)),
            ),
            child: Row(
              children: [
                const Icon(Icons.vibration, color: Color(0xFF1D9E75)),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Shake-to-SOS',
                          style: TextStyle(color: Colors.white,
                              fontWeight: FontWeight.bold)),
                      Text('Shake phone 3x to trigger',
                          style: TextStyle(color: Color(0xFFB0BEC5), fontSize: 12)),
                    ],
                  ),
                ),
                Switch(
                  value: _shakeEnabled,
                  onChanged: (v) => setState(() => _shakeEnabled = v),
                  activeColor: const Color(0xFF1D9E75),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Quick action buttons
          Row(
            children: [
              Expanded(
                child: _quickAction(
                  icon: Icons.phone,
                  label: 'Call 112',
                  color: const Color(0xFFE24B4A),
                  onTap: () async {
                    final uri = Uri.parse('tel:112');
                    if (await canLaunchUrl(uri)) await launchUrl(uri);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _quickAction(
                  icon: Icons.share_location,
                  label: 'Share Location',
                  color: const Color(0xFF1D9E75),
                  onTap: () async {
                    final uri = Uri.parse(
                        'https://maps.google.com/?q=$_location');
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri,
                          mode: LaunchMode.externalApplication);
                    }
                  },
                ),
              ),
            ],
          ),
          if (_sosActive) ...[
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _cancelSOS,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16213e),
                  side: const BorderSide(color: Color(0xFFE24B4A)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('CANCEL SOS',
                    style: TextStyle(color: Color(0xFFE24B4A),
                        fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _quickAction({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF16213e),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.5)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 6),
            Text(label,
                style: TextStyle(color: color, fontSize: 12,
                    fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  // ── CONTACTS TAB ───────────────────────────────────────────────────────────
  Widget _buildContactsTab() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Trusted Contacts',
              style: TextStyle(color: Colors.white, fontSize: 22,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          const Text('Alerted automatically during SOS',
              style: TextStyle(color: Color(0xFFB0BEC5), fontSize: 13)),
          const SizedBox(height: 20),
          Expanded(
            child: _contacts.isEmpty
                ? const Center(
                    child: Text('No contacts added yet.\nTap + to add.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFFB0BEC5))))
                : ListView.builder(
                    itemCount: _contacts.length,
                    itemBuilder: (_, i) => _contactCard(_contacts[i], i),
                  ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _showAddContactDialog,
              icon: const Icon(Icons.add),
              label: const Text('Add Trusted Contact'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFE24B4A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contactCard(Map<String, String> contact, int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF16213e),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2a2a4a)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFFE24B4A).withOpacity(0.2),
            child: Text(
              contact['name']![0].toUpperCase(),
              style: const TextStyle(color: Color(0xFFE24B4A),
                  fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(contact['name']!,
                    style: const TextStyle(color: Colors.white,
                        fontWeight: FontWeight.bold)),
                Text(contact['phone']!,
                    style: const TextStyle(color: Color(0xFFB0BEC5),
                        fontSize: 13)),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Color(0xFFE24B4A)),
            onPressed: () => _deleteContact(index),
          ),
        ],
      ),
    );
  }

  void _showAddContactDialog() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF16213e),
        title: const Text('Add Contact',
            style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Name',
                labelStyle: TextStyle(color: Color(0xFFB0BEC5)),
                enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF2a2a4a))),
                focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFFE24B4A))),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                labelStyle: TextStyle(color: Color(0xFFB0BEC5)),
                enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF2a2a4a))),
                focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFFE24B4A))),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel',
                style: TextStyle(color: Color(0xFFB0BEC5))),
          ),
          TextButton(
            onPressed: () async {
              if (nameCtrl.text.isNotEmpty && phoneCtrl.text.isNotEmpty) {
                await _saveContact(nameCtrl.text, phoneCtrl.text);
                if (mounted) Navigator.pop(context);
              }
            },
            child: const Text('Save',
                style: TextStyle(color: Color(0xFFE24B4A))),
          ),
        ],
      ),
    );
  }

  Future<void> _saveContact(String name, String phone) async {
    final prefs = await SharedPreferences.getInstance();
    final names = prefs.getStringList('contact_names') ?? [];
    final phones = prefs.getStringList('contact_phones') ?? [];
    names.add(name);
    phones.add(phone);
    await prefs.setStringList('contact_names', names);
    await prefs.setStringList('contact_phones', phones);
    _loadContacts();
  }

  Future<void> _deleteContact(int index) async {
    final prefs = await SharedPreferences.getInstance();
    final names = prefs.getStringList('contact_names') ?? [];
    final phones = prefs.getStringList('contact_phones') ?? [];
    names.removeAt(index);
    phones.removeAt(index);
    await prefs.setStringList('contact_names', names);
    await prefs.setStringList('contact_phones', phones);
    _loadContacts();
  }

  // ── SETTINGS TAB ──────────────────────────────────────────────────────────
  Widget _buildSettingsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Settings',
              style: TextStyle(color: Colors.white, fontSize: 22,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          _settingsTile(
            icon: Icons.volume_up,
            title: '100dB Alarm',
            subtitle: 'Sound alarm on SOS',
            value: _alarmEnabled,
            onChanged: (v) => setState(() => _alarmEnabled = v),
            color: const Color(0xFFE24B4A),
          ),
          _settingsTile(
            icon: Icons.vibration,
            title: 'Shake-to-SOS',
            subtitle: 'Shake phone to trigger alert',
            value: _shakeEnabled,
            onChanged: (v) => setState(() => _shakeEnabled = v),
            color: const Color(0xFF1D9E75),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF16213e),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('About GuardianX',
                    style: TextStyle(color: Colors.white,
                        fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                const Text(
                  'GuardianX is a women safety toolkit that works even without internet. '
                  'Features include SOS alerts, live location sharing, shake detection, '
                  'and 100dB alarm.',
                  style: TextStyle(color: Color(0xFFB0BEC5), fontSize: 13,
                      height: 1.5),
                ),
                const SizedBox(height: 12),
                const Text('Defense. Detection. Dignity.',
                    style: TextStyle(color: Color(0xFFE24B4A),
                        fontStyle: FontStyle.italic)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _settingsTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required Color color,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF16213e),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(color: Colors.white,
                        fontWeight: FontWeight.bold)),
                Text(subtitle,
                    style: const TextStyle(color: Color(0xFFB0BEC5),
                        fontSize: 12)),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged, activeColor: color),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1a1a2e),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0d0d1a),
        title: RichText(
          text: const TextSpan(
            children: [
              TextSpan(
                text: 'GUARDIAN',
                style: TextStyle(color: Colors.white,
                    fontWeight: FontWeight.bold, fontSize: 20,
                    letterSpacing: 2),
              ),
              TextSpan(
                text: 'X',
                style: TextStyle(color: Color(0xFFE24B4A),
                    fontWeight: FontWeight.bold, fontSize: 20),
              ),
            ],
          ),
        ),
        actions: [
          if (_sosActive)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE24B4A),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text('SOS ACTIVE',
                      style: TextStyle(color: Colors.white,
                          fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
        ],
      ),
      body: _buildPage(),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF0d0d1a),
        selectedItemColor: const Color(0xFFE24B4A),
        unselectedItemColor: const Color(0xFF64748B),
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.shield), label: 'Home'),
          BottomNavigationBarItem(
              icon: Icon(Icons.contacts), label: 'Contacts'),
          BottomNavigationBarItem(
              icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}