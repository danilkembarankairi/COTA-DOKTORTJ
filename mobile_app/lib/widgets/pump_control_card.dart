import 'package:flutter/material.dart';

class PumpControlCard extends StatefulWidget {
  final bool isOn;
  final VoidCallback onToggle;

  const PumpControlCard({
    super.key,
    required this.isOn,
    required this.onToggle,
  });

  State<PumpControlCard> createState() => _PumpControlCardState();
}

class _PumpControlCardState extends State<PumpControlCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rippleController;

  void initState() {
    super.initState();
    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
  }

  void dispose() {
    _rippleController.dispose();
    super.dispose();
  }

  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isOn = widget.isOn;

    final List<Color> cardGradient = isOn
        ? const [
            Color(0xFF059669),
            Color(0xFF0D9488),
            Color(0xFF047857),
          ]
        : isDark
            ? const [
                Color(0xFF172B38),
                Color(0xFF101F29),
              ]
            : const [
                Color(0xFF0F2922),
                Color(0xFF163A30),
              ];

    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: cardGradient,
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: isOn
              ? const Color(0xFF6EE7B7).withOpacity(0.55)
              : Colors.white.withOpacity(0.10),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: isOn
                ? const Color(0xFF10B981).withOpacity(0.38)
                : const Color(0xFF064E3B).withOpacity(isDark ? 0.35 : 0.22),
            blurRadius: 24,
            offset: const Offset(0, 12),
            spreadRadius: -4,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Stack(
          children: [
            // Dekorasi cahaya ambient
            Positioned(
              top: -35,
              right: -25,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      (isOn ? Colors.white : const Color(0xFF10B981))
                          .withOpacity(isOn ? 0.22 : 0.16),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -40,
              left: 30,
              child: Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.04),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  // Tactile 3D Water Turbine / Droplet Orb
                  AnimatedBuilder(
                    animation: _rippleController,
                    builder: (context, child) {
                      final glowScale =
                          isOn ? 1.0 + (_rippleController.value * 0.08) : 1.0;
                      return Transform.scale(
                        scale: glowScale,
                        child: Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: isOn
                                  ? [
                                      Colors.white,
                                      const Color(0xFFD1FAE5),
                                    ]
                                  : [
                                      Colors.white.withOpacity(0.14),
                                      Colors.white.withOpacity(0.06),
                                    ],
                            ),
                            border: Border.all(
                              color: Colors.white.withOpacity(isOn ? 0.8 : 0.18),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: isOn
                                    ? Colors.white.withOpacity(0.35)
                                    : Colors.black.withOpacity(0.25),
                                blurRadius: isOn ? 16 : 8,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Icon(
                            isOn
                                ? Icons.water_drop_rounded
                                : Icons.power_settings_new_rounded,
                            color: isOn
                                ? const Color(0xFF059669)
                                : const Color(0xFF6EE7B7),
                            size: 30,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: isOn
                                ? Colors.white.withOpacity(0.22)
                                : const Color(0xFF10B981).withOpacity(0.16),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: isOn
                                  ? Colors.white.withOpacity(0.35)
                                  : const Color(0xFF10B981).withOpacity(0.35),
                            ),
                          ),
                          child: Text(
                            isOn ? 'ALIRAN AKTIF' : 'MODE SIAGA',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                              color: isOn
                                  ? Colors.white
                                  : const Color(0xFF6EE7B7),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Pompa Irigasi Utama',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isOn
                              ? 'Menyiram lahan saat ini • Ketuk untuk hentikan'
                              : 'Pompa nonaktif • Ketuk tombol untuk menyiram',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: Colors.white.withOpacity(0.78),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Tactile Pill Action Switch
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: widget.onToggle,
                      borderRadius: BorderRadius.circular(16),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: isOn
                              ? Colors.white
                              : const Color(0xFF10B981),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: (isOn
                                      ? Colors.black
                                      : const Color(0xFF10B981))
                                  .withOpacity(isOn ? 0.16 : 0.4),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isOn
                                  ? Icons.stop_circle_outlined
                                  : Icons.play_arrow_rounded,
                              size: 22,
                              color: isOn
                                  ? const Color(0xFFDC2626)
                                  : Colors.white,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isOn ? 'STOP' : 'SIRAM',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                                color: isOn
                                    ? const Color(0xFFDC2626)
                                    : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
