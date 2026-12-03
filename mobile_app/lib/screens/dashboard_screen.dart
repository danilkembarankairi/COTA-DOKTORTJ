import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/mqtt_service.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../widgets/sensor_card.dart';
import '../widgets/pump_control_card.dart';
import 'charts_screen.dart';
import 'schedule_screen.dart';
import 'threshold_screen.dart';
import 'settings_screen.dart';
import 'notification_screen.dart';
import 'device_management_screen.dart';
import '../providers/device_provider.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with TickerProviderStateMixin {
  StreamSubscription? _mqttSubscription;

  int _unreadNotifications = 0;
  final List<Map<String, dynamic>> _notificationHistory = [];
  String? _syncedDeviceId;
  String? _avatarEmoji;

  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  late final AnimationController _gradientController;
  late final Animation<double> _gradientAnimation;

  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _pulseAnimation =
        Tween<double>(begin: 1.0, end: 1.15).animate(_pulseController);

    _gradientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);
    _gradientAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _gradientController, curve: Curves.easeInOut),
    );

    _loadAvatar();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final deviceProvider =
          Provider.of<DeviceProvider>(context, listen: false);
      final authService = Provider.of<AuthService>(context, listen: false);
      final mqttService = Provider.of<MQTTService>(context, listen: false);

      await deviceProvider.fetchDevices(authService);

      if (deviceProvider.selectedDevice != null) {
        mqttService.setCurrentDevice(deviceProvider.selectedDevice!.deviceId);
      }

      mqttService.connect();
      _listenToMqttNotifications();
    });
  }

  Future<void> _loadAvatar() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _avatarEmoji = prefs.getString('avatarEmoji');
    });
  }

  void dispose() {
    _pulseController.dispose();
    _gradientController.dispose();
    _mqttSubscription?.cancel();
    super.dispose();
  }

  void _listenToMqttNotifications() {
    final mqttService = Provider.of<MQTTService>(context, listen: false);

    _mqttSubscription = mqttService.messageStream.listen((message) async {
      if (message['topic'].toString().contains('/notifications')) {
        try {
          final payload = message['payload'];
          if (payload == null) return;

          final data = jsonDecode(payload);
          final type = (data['type'] ?? data['TYPE'] ?? 'warning')
              .toString()
              .toLowerCase();
          final msg = data['message'] ?? data['MESSAGE'] ?? 'Tidak ada pesan';

          if (!mounted) return;
          setState(() {
            _notificationHistory.insert(0, {
              'type': type,
              'message': msg,
              'time': DateTime.now(),
            });
            if (type == 'warning' || type == 'error') {
              _unreadNotifications++;
            }
          });

          final prefs = await SharedPreferences.getInstance();
          final isNotifEnabled = prefs.getBool('isNotificationEnabled') ?? true;
          if (isNotifEnabled && mounted) {
            _showSystemNotification(type, msg);
          }
        } catch (e) {
          debugPrint('❌ Gagal parse notifikasi: $e');
        }
      }
    });
  }

  void _showSystemNotification(String type, String msg) {
    String title = '✅ Kondisi Normal';
    Color bgColor = const Color(0xFF10B981);

    if (type == 'warning') {
      title = '⚠️ Peringatan Sistem';
      bgColor = const Color(0xFFF59E0B);
    } else if (type == 'error') {
      title = '🚨 Error Kritis';
      bgColor = const Color(0xFFEF4444);
    }

    NotificationService.showNotification(
      title: title,
      body: msg,
      payload: type,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                type == 'error'
                    ? Icons.error_outline
                    : (type == 'warning'
                        ? Icons.warning_amber_rounded
                        : Icons.check_circle_outline),
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    msg,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: bgColor,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Selamat Pagi';
    if (hour < 15) return 'Selamat Siang';
    if (hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  IconData _getGreetingIcon() {
    final hour = DateTime.now().hour;
    if (hour < 12) return Icons.wb_sunny_rounded;
    if (hour < 15) return Icons.wb_sunny_outlined;
    if (hour < 18) return Icons.wb_twilight_rounded;
    return Icons.nightlight_round;
  }

  Widget build(BuildContext context) {
    final mqttService = Provider.of<MQTTService>(context);
    final authService = Provider.of<AuthService>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final lastMsgTime = mqttService.lastMessageTime;
    final bool hasRealData = lastMsgTime != null &&
        DateTime.now().difference(lastMsgTime).inSeconds < 15;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Consumer2<DeviceProvider, MQTTService>(
        builder: (context, deviceProvider, mqttConsumer, child) {
          final selectedDevice = deviceProvider.selectedDevice;
          final selectedId = selectedDevice?.deviceId;
          if (selectedId != null && selectedId != _syncedDeviceId) {
            _syncedDeviceId = selectedId;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                mqttConsumer.setCurrentDevice(selectedId);
              }
            });
          }

          return CustomScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: _buildLayeredHeroSection(
                  context: context,
                  authService: authService,
                  deviceProvider: deviceProvider,
                  mqttService: mqttConsumer,
                  isDark: isDark,
                  hasRealData: hasRealData,
                ),
              ),
              if (deviceProvider.isLoading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: CircularProgressIndicator(color: Color(0xFF10B981)),
                  ),
                )
              else if (selectedDevice == null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyState(isDark),
                )
              else
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. MENU AKSES CEPAT (BENTO DOCK)
                        _buildQuickActionsDock(isDark),
                        const SizedBox(height: 22),

                        // 2. KONTROL IRIGASI
                        _buildSectionHeader(
                          title: 'Kontrol Irigasi',
                          subtitle: 'Kendali pompa langsung via Cloud MQTT',
                          icon: Icons.water_drop_rounded,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 14),
                        PumpControlCard(
                          isOn: mqttConsumer.isPumpOn,
                          onToggle: () {
                            if (!mqttConsumer.isConnected) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Tidak terhubung ke Cloud. Periksa koneksi internet.'),
                                  backgroundColor: Color(0xFFEF4444),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return;
                            }

                            if (!mqttConsumer.isDeviceOnline) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      '⚠️ Perangkat Offline! Tidak dapat mengontrol pompa. Cek listrik atau WiFi.'),
                                  backgroundColor: Color(0xFFF59E0B),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return;
                            }

                            mqttConsumer.controlPump(!mqttConsumer.isPumpOn);
                          },
                        ),
                        const SizedBox(height: 28),

                        // 3. TELEMETRI SENSOR REAL-TIME (BENTO 2x2)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: _buildSectionHeader(
                                title: 'Telemetri Lahan',
                                subtitle: 'Pembacaan sensor langsung dari alat',
                                icon: Icons.sensors_rounded,
                                isDark: isDark,
                              ),
                            ),
                            const SizedBox(width: 8),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              child: hasRealData
                                  ? _buildLiveBadge()
                                  : _buildNoDataBadge(isDark),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        GridView.count(
                          crossAxisCount: 2,
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: 0.86,
                          children: [
                            SensorCard(
                              title: 'Kelembaban Tanah',
                              value: hasRealData
                                  ? mqttConsumer.soilMoisture.toStringAsFixed(1)
                                  : '0.0',
                              unit: '%',
                              icon: Icons.water_drop_rounded,
                              color: const Color(0xFF2563EB),
                              progress: hasRealData
                                  ? mqttConsumer.soilMoisture / 100
                                  : 0,
                              rangeLabel: 'Ideal: 30% – 60%',
                              status: !hasRealData
                                  ? 'Menunggu'
                                  : (mqttConsumer.soilMoisture < 30
                                      ? 'Kering'
                                      : (mqttConsumer.soilMoisture < 60
                                          ? 'Normal'
                                          : 'Basah')),
                            ),
                            SensorCard(
                              title: 'Suhu Lingkungan',
                              value: hasRealData
                                  ? mqttConsumer.temperature.toStringAsFixed(1)
                                  : '0.0',
                              unit: '°C',
                              icon: Icons.thermostat_rounded,
                              color: const Color(0xFFEA580C),
                              progress: hasRealData
                                  ? mqttConsumer.temperature / 50
                                  : 0,
                              rangeLabel: 'Ideal: 20°C – 35°C',
                              status: !hasRealData
                                  ? 'Menunggu'
                                  : (mqttConsumer.temperature < 20
                                      ? 'Dingin'
                                      : (mqttConsumer.temperature < 35
                                          ? 'Normal'
                                          : 'Panas')),
                            ),
                            SensorCard(
                              title: 'pH Air',
                              value: hasRealData
                                  ? mqttConsumer.ph.toStringAsFixed(1)
                                  : '0.0',
                              unit: 'pH',
                              icon: Icons.science_rounded,
                              color: const Color(0xFF9333EA),
                              progress: hasRealData ? mqttConsumer.ph / 14 : 0,
                              rangeLabel: 'Ideal: 5.5 – 6.5 pH',
                              status: !hasRealData
                                  ? 'Menunggu'
                                  : ((mqttConsumer.ph >= 5.5 &&
                                          mqttConsumer.ph <= 6.5)
                                      ? 'Ideal'
                                      : 'Tidak Ideal'),
                            ),
                            _buildAnalyticsPreviewCard(isDark),
                          ],
                        ),
                        const SizedBox(height: 22),

                        // 4. BANNER OTOMASI PENJADWALAN
                        _buildAutomationBanner(isDark),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  // ============================================================================
  // LAYERED CURVED HERO HEADER + OVERLAPPING FLOATING GARDEN HEALTH CARD
  // ============================================================================
  Widget _buildLayeredHeroSection({
    required BuildContext context,
    required AuthService authService,
    required DeviceProvider deviceProvider,
    required MQTTService mqttService,
    required bool isDark,
    required bool hasRealData,
  }) {
    final userName = authService.user?.name ?? 'Petani COTA';
    final selectedDevice = deviceProvider.selectedDevice;

    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            // CURVED DEEP EMERALD HERO BACKGROUND
            AnimatedBuilder(
              animation: _gradientAnimation,
              builder: (context, child) {
                final t = _gradientAnimation.value;
                return Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        const Color(0xFF0F2922),
                        Color.lerp(const Color(0xFF13332A),
                            const Color(0xFF163A30), t)!,
                        const Color(0xFF0F2922),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF064E3B)
                            .withOpacity(isDark ? 0.35 : 0.18),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipRect(
                    child: Stack(
                      children: [
                        // Subtle architectural grid
                        Positioned.fill(
                          child: Opacity(
                            opacity: isDark ? 0.04 : 0.06,
                            child: CustomPaint(
                              painter: _GridPatternPainter(),
                            ),
                          ),
                        ),
                        // Ambient radial orb kanan atas
                        Positioned(
                          top: -45 + (t * 12),
                          right: -35,
                          child: Container(
                            width: 190,
                            height: 190,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  const Color(0xFF6EE7B7).withOpacity(0.24),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Ambient radial orb kiri bawah
                        Positioned(
                          bottom: -50,
                          left: -30,
                          child: Container(
                            width: 160,
                            height: 160,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  Colors.white.withOpacity(0.10),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                        SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // TOP BAR: COTA LOGO (TRANSPARAN) + USER GREETING + GLASS ACTIONS
                                Row(
                                  children: [
                                    // COTA Brand Logo PNG langsung tanpa background putih
                                    SizedBox(
                                      width: 58,
                                      height: 54,
                                      child: Transform.translate(
                                        offset: const Offset(0, 5),
                                        child: Transform.scale(
                                          scale: 1.45,
                                          child: Image.asset(
                                            'assets/logo_cota.png',
                                            fit: BoxFit.contain,
                                            filterQuality: FilterQuality.high,
                                            errorBuilder:
                                                (context, error, stackTrace) {
                                              return const Center(
                                                child: Icon(
                                                  Icons.eco_rounded,
                                                  color: Color(0xFF6EE7B7),
                                                  size: 30,
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                _getGreetingIcon(),
                                                color: const Color(0xFFA7F3D0),
                                                size: 13,
                                              ),
                                              const SizedBox(width: 5),
                                              Flexible(
                                                child: Text(
                                                  _getGreeting(),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: Colors.white
                                                        .withOpacity(0.88),
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: 0.2,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          GestureDetector(
                                            onTap: () async {
                                              await Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      const SettingsScreen(),
                                                ),
                                              );
                                              _loadAvatar();
                                            },
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (_avatarEmoji != null &&
                                                    _avatarEmoji!
                                                        .isNotEmpty) ...[
                                                  Text(
                                                    _avatarEmoji!,
                                                    style: const TextStyle(
                                                        fontSize: 16),
                                                  ),
                                                  const SizedBox(width: 5),
                                                ],
                                                Flexible(
                                                  child: Text(
                                                    userName,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 18,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      letterSpacing: -0.3,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _buildGlassIconButton(
                                      icon: Icons.devices_rounded,
                                      onTap: () => _showDeviceSelector(
                                          context, deviceProvider),
                                    ),
                                    const SizedBox(width: 8),
                                    _buildGlassIconButton(
                                      icon: Icons.notifications_none_rounded,
                                      badge: _unreadNotifications > 0
                                          ? _unreadNotifications
                                          : null,
                                      onTap: () {
                                        setState(() {
                                          _unreadNotifications = 0;
                                        });
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                NotificationHistoryScreen(
                                              history: _notificationHistory,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(width: 8),
                                    _buildGlassIconButton(
                                      icon: Icons.settings_outlined,
                                      onTap: () async {
                                        await Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const SettingsScreen(),
                                          ),
                                        );
                                        _loadAvatar();
                                      },
                                    ),
                                  ],
                                ),
                                if (selectedDevice != null) ...[
                                  const SizedBox(height: 10),
                                  // INTERACTIVE DEVICE SELECTOR CHIP
                                  GestureDetector(
                                    onTap: () => _showDeviceSelector(
                                        context, deviceProvider),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 7),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withOpacity(0.18),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: Colors.white.withOpacity(0.18),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          AnimatedBuilder(
                                            animation: _pulseController,
                                            builder: (context, child) {
                                              return Container(
                                                width: 8,
                                                height: 8,
                                                decoration: BoxDecoration(
                                                  color: hasRealData
                                                      ? const Color(0xFF34D399)
                                                      : const Color(0xFFFBBF24),
                                                  shape: BoxShape.circle,
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: (hasRealData
                                                              ? const Color(
                                                                  0xFF34D399)
                                                              : const Color(
                                                                  0xFFFBBF24))
                                                          .withOpacity(0.6),
                                                      blurRadius: 6,
                                                      spreadRadius: 1,
                                                    ),
                                                  ],
                                                ),
                                              );
                                            },
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              selectedDevice.location.isNotEmpty
                                                  ? '${selectedDevice.deviceName} • ${selectedDevice.location}'
                                                  : selectedDevice.deviceName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            color:
                                                Colors.white.withOpacity(0.85),
                                            size: 16,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),

        // KARTU STATUS KEBUN DI BAWAH HEADER (RAPI TANPA MEMBUAT HEADER PANJANG KE BAWAH)
        if (selectedDevice != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: _buildFloatingGardenCard(
              mqttService: mqttService,
              isDark: isDark,
              hasRealData: hasRealData,
            ),
          ),
      ],
    );
  }

  Widget _buildFloatingGardenCard({
    required MQTTService mqttService,
    required bool isDark,
    required bool hasRealData,
  }) {
    final isConnected = mqttService.isConnected;
    final isPumpRunning = mqttService.isPumpOn;

    // Evaluasi kondisi kebun secara cerdas tanpa menduplikasi kartu besar
    String headline;
    String desc;
    Color accent;
    IconData heroIcon;

    if (!isConnected) {
      headline = 'Terputus dari Cloud';
      desc = 'Hubungkan kembali MQTT untuk memantau sensor & pompa.';
      accent = const Color(0xFFEF4444);
      heroIcon = Icons.cloud_off_rounded;
    } else if (!hasRealData) {
      headline = 'Menunggu Transmisi Alat';
      desc = 'Cloud aktif • Menunggu paket sensor terbaru dari ESP32.';
      accent = const Color(0xFFF59E0B);
      heroIcon = Icons.sensors_rounded;
    } else if (mqttService.soilMoisture < 30) {
      headline = 'Tanah Kering • Butuh Air';
      desc = 'Kelembaban di bawah 30%. Nyalakan pompa atau cek otomasi.';
      accent = const Color(0xFFF59E0B);
      heroIcon = Icons.water_drop_outlined;
    } else if (mqttService.ph < 5.5 || mqttService.ph > 6.5) {
      headline = 'pH Air Perlu Perhatian';
      desc = 'Tingkat pH air di luar rentang ideal 5.5–6.5.';
      accent = const Color(0xFFA855F7);
      heroIcon = Icons.science_rounded;
    } else {
      headline = 'Kondisi Kebun Optimal';
      desc = 'Kelembaban, suhu, dan pH air berada pada batas aman.';
      accent = const Color(0xFF10B981);
      heroIcon = Icons.eco_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF152632) : Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color:
              isDark ? Colors.white.withOpacity(0.10) : const Color(0xFFDCEAE4),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.48)
                : const Color(0xFF064E3B).withOpacity(0.12),
            blurRadius: 28,
            offset: const Offset(0, 14),
            spreadRadius: -4,
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      accent.withOpacity(0.22),
                      accent.withOpacity(0.08),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: accent.withOpacity(0.28)),
                ),
                child: Icon(heroIcon, color: accent, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            headline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      desc,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // RECESSED CONNECTION & TELEMETRY STRIP
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0D1820) : const Color(0xFFF3F8F6),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? Colors.white.withOpacity(0.05)
                    : const Color(0xFFE2ECE8),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: hasRealData
                        ? const Color(0xFF10B981)
                        : (isConnected
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFFEF4444)),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasRealData
                        ? 'MQTT Live • Data real-time aktif'
                        : (isConnected
                            ? 'Broker Terhubung • Alat Standby'
                            : 'Koneksi MQTT Terputus'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFF334155),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    if (isConnected) {
                      if (isPumpRunning) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                '⚠️ Matikan pompa terlebih dahulu sebelum memutus koneksi!'),
                            backgroundColor: Color(0xFFEF4444),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }
                      mqttService.disconnect();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Koneksi MQTT diputuskan manual'),
                          backgroundColor: Color(0xFFF59E0B),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    } else {
                      mqttService.connect();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Menghubungkan ulang ke Cloud MQTT...'),
                          backgroundColor: Color(0xFF10B981),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: isConnected
                          ? (isDark
                              ? Colors.white.withOpacity(0.08)
                              : Colors.white)
                          : const Color(0xFF10B981),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isConnected
                            ? (isDark
                                ? Colors.white.withOpacity(0.12)
                                : const Color(0xFFD1DFD9))
                            : const Color(0xFF10B981),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isConnected
                              ? Icons.link_off_rounded
                              : Icons.refresh_rounded,
                          size: 13,
                          color: isConnected
                              ? (isDark
                                  ? Colors.white70
                                  : const Color(0xFF475569))
                              : Colors.white,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isConnected ? 'Putuskan' : 'Hubungkan',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: isConnected
                                ? (isDark
                                    ? Colors.white
                                    : const Color(0xFF334155))
                                : Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================================
  // QUICK ACCESS BENTO DOCK (4 FITUR UTAMA)
  // ============================================================================
  Widget _buildQuickActionsDock(bool isDark) {
    return Row(
      children: [
          Expanded(
            child: _buildQuickActionTile(
              icon: Icons.show_chart_rounded,
              label: 'Grafik',
              color: const Color(0xFF0D9488),
              isDark: isDark,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ChartsScreen()),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _buildQuickActionTile(
              icon: Icons.schedule_rounded,
              label: 'Jadwal',
              color: const Color(0xFF059669),
              isDark: isDark,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ScheduleScreen()),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _buildQuickActionTile(
              icon: Icons.tune_rounded,
              label: 'Threshold',
              color: const Color(0xFFD97706),
              isDark: isDark,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ThresholdScreen()),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _buildQuickActionTile(
              icon: Icons.memory_rounded,
              label: 'Device',
              color: const Color(0xFF4F46E5),
              isDark: isDark,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const DeviceManagementScreen()),
              ),
            ),
          ),
        ],
    );
  }

  Widget _buildQuickActionTile({
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF13222C) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? Colors.white.withOpacity(0.07)
                  : color.withOpacity(0.14),
            ),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withOpacity(0.32)
                    : color.withOpacity(0.08),
                blurRadius: 14,
                offset: const Offset(0, 6),
                spreadRadius: -2,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      color.withOpacity(isDark ? 0.28 : 0.16),
                      color.withOpacity(isDark ? 0.12 : 0.06),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? const Color(0xFFE2E8F0)
                      : const Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================================
  // ANALYTICS SPARKLINE BENTO CARD (KARTU KE-4 DI GRID 2x2)
  // ============================================================================
  Widget _buildAnalyticsPreviewCard(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0F766E),
            Color(0xFF0D9488),
            Color(0xFF059669),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF5EEAD4).withOpacity(0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0D9488).withOpacity(isDark ? 0.35 : 0.28),
            blurRadius: 20,
            offset: const Offset(0, 10),
            spreadRadius: -4,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ChartsScreen()),
              );
            },
            child: Stack(
              children: [
                Positioned(
                  top: -25,
                  right: -20,
                  child: Container(
                    width: 95,
                    height: 95,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withOpacity(0.10),
                    ),
                  ),
                ),
                // Decorative Sparkline Wave di bagian bawah kartu
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 70,
                  child: CustomPaint(
                    painter: _SparklinePreviewPainter(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.20),
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.30),
                              ),
                            ),
                            child: const Icon(
                              Icons.insights_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.18),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.arrow_outward_rounded,
                              color: Colors.white,
                              size: 15,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          '24J • 7H • 30H',
                          style: TextStyle(
                            color: Color(0xFF99F6E4),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Analitik Grafik',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Pantau histori & tren lahan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.85),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================================
  // BOTTOM AUTOMATION & SCHEDULE FEATURE CARD
  // ============================================================================
  Widget _buildAutomationBanner(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF13222C) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? const Color(0xFF10B981).withOpacity(0.25)
              : const Color(0xFFD4E7DF),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.35)
                : const Color(0xFF059669).withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
            spreadRadius: -2,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ScheduleScreen()),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF10B981), Color(0xFF047857)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF10B981).withOpacity(0.32),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Otomasi & Jadwal Penyiraman',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color:
                              isDark ? Colors.white : const Color(0xFF0F172A),
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Atur jadwal siram rutin harian secara otomatis',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    color: Color(0xFF10B981),
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return Transform.scale(
                  scale: _pulseAnimation.value,
                  child: Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          const Color(0xFF10B981).withOpacity(0.20),
                          const Color(0xFF059669).withOpacity(0.08),
                        ],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF10B981).withOpacity(0.3),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.agriculture_rounded,
                      size: 60,
                      color: Color(0xFF10B981),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 28),
            Text(
              'Belum Ada Perangkat Aktif',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 310),
              child: Text(
                'Hubungkan modul ESP32 Anda untuk mulai memantau kelembaban, suhu, pH air, dan kontrol pompa otomatis.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                  fontSize: 14,
                  height: 1.55,
                ),
              ),
            ),
            const SizedBox(height: 30),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const DeviceManagementScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
              label: const Text(
                'Kelola & Tambah Device',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGlassIconButton({
    required IconData icon,
    required VoidCallback onTap,
    int? badge,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.14),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: Colors.white.withOpacity(0.22), width: 1),
        ),
        child: Stack(
          children: [
            Center(child: Icon(icon, color: Colors.white, size: 20)),
            if (badge != null)
              Positioned(
                top: 4,
                right: 4,
                child: Container(
                  constraints:
                      const BoxConstraints(minWidth: 17, minHeight: 17),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Center(
                    child: Text(
                      '$badge',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isDark,
  }) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF10B981).withOpacity(isDark ? 0.24 : 0.16),
                const Color(0xFF059669).withOpacity(isDark ? 0.10 : 0.06),
              ],
            ),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: const Color(0xFF10B981).withOpacity(0.22),
            ),
          ),
          child: Icon(icon, color: const Color(0xFF10B981), size: 18),
        ),
        const SizedBox(width: 11),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  letterSpacing: -0.2,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLiveBadge() {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final pulse = _pulseAnimation.value;
        return Container(
          key: const ValueKey('live'),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF10B981).withOpacity(0.14),
            borderRadius: BorderRadius.circular(999),
            border:
                Border.all(color: const Color(0xFF10B981).withOpacity(0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF10B981).withOpacity(
                          (0.3 + (pulse - 1.0) * 2).clamp(0.0, 1.0)),
                      blurRadius: 6,
                      spreadRadius: pulse > 1.075 ? 1.5 : 0.5,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'LIVE',
                style: TextStyle(
                  color: Color(0xFF10B981),
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNoDataBadge(bool isDark) {
    return Container(
      key: const ValueKey('nodata'),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withOpacity(0.06)
            : const Color(0xFFE2E8F0).withOpacity(0.7),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color:
              isDark ? Colors.white.withOpacity(0.10) : const Color(0xFFCBD5E1),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.sensors_off_rounded,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            size: 12,
          ),
          const SizedBox(width: 5),
          Text(
            'STANDBY',
            style: TextStyle(
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }

  void _showDeviceSelector(
      BuildContext context, DeviceProvider deviceProvider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.72,
          ),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF101E27) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withOpacity(0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withOpacity(0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.devices_rounded,
                          color: Color(0xFF10B981), size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pilih Perangkat Aktif',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            '${deviceProvider.devices.length} modul ESP32 terdaftar',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: deviceProvider.devices.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(40),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.devices_other_rounded,
                                size: 48, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            Text(
                              'Belum ada perangkat terdaftar',
                              style: TextStyle(
                                color: Colors.grey.shade500,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: deviceProvider.devices.length,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        itemBuilder: (context, index) {
                          final device = deviceProvider.devices[index];
                          final isSelected =
                              device.id == deviceProvider.selectedDevice?.id;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () {
                                  deviceProvider.selectDevice(device);
                                  Provider.of<MQTTService>(this.context,
                                          listen: false)
                                      .setCurrentDevice(device.deviceId);
                                  Navigator.pop(sheetContext);
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? const Color(0xFF10B981)
                                            .withOpacity(isDark ? 0.16 : 0.08)
                                        : (isDark
                                            ? const Color(0xFF162834)
                                            : const Color(0xFFF8FAFC)),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: isSelected
                                          ? const Color(0xFF10B981)
                                          : (isDark
                                              ? Colors.white.withOpacity(0.06)
                                              : const Color(0xFFE2E8F0)),
                                      width: isSelected ? 1.8 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? const Color(0xFF10B981)
                                              : Colors.grey.withOpacity(0.15),
                                          borderRadius:
                                              BorderRadius.circular(13),
                                        ),
                                        child: Icon(
                                          Icons.memory_rounded,
                                          color: isSelected
                                              ? Colors.white
                                              : Colors.grey,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              device.deviceName,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14.5,
                                                color: isDark
                                                    ? Colors.white
                                                    : const Color(0xFF0F172A),
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              device.location.isNotEmpty
                                                  ? '${device.location} • ${device.deviceId}'
                                                  : device.deviceId,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: isDark
                                                    ? const Color(0xFF94A3B8)
                                                    : const Color(0xFF64748B),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isSelected)
                                        const Icon(
                                          Icons.check_circle_rounded,
                                          color: Color(0xFF10B981),
                                          size: 22,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 22),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      Navigator.push(
                        this.context,
                        MaterialPageRoute(
                          builder: (_) => const DeviceManagementScreen(),
                        ),
                      );
                    },
                    icon:
                        const Icon(Icons.add_circle_outline_rounded, size: 19),
                    label: const Text(
                      'Kelola / Tambah Perangkat',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GridPatternPainter extends CustomPainter {
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    const spacing = 24.0;
    for (double i = 0; i < size.width; i += spacing) {
      canvas.drawLine(Offset(i, 0), Offset(i, size.height), paint);
    }
    for (double i = 0; i < size.height; i += spacing) {
      canvas.drawLine(Offset(0, i), Offset(size.width, i), paint);
    }
  }

  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SparklinePreviewPainter extends CustomPainter {
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height * 0.72)
      ..cubicTo(
        size.width * 0.22,
        size.height * 0.35,
        size.width * 0.42,
        size.height * 0.82,
        size.width * 0.65,
        size.height * 0.28,
      )
      ..cubicTo(
        size.width * 0.80,
        size.height * 0.05,
        size.width * 0.90,
        size.height * 0.42,
        size.width,
        size.height * 0.18,
      );

    final fillPath = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withOpacity(0.22),
          Colors.white.withOpacity(0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final strokePaint = Paint()
      ..color = Colors.white.withOpacity(0.55)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, strokePaint);
  }

  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
