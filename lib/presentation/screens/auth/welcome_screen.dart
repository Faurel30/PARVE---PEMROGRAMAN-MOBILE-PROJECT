import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import 'login_screen.dart';
import 'register_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );
    _fadeAnim = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeOutCubic,
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.03),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: Curves.easeOutCubic,
      ),
    );
    _entranceController.forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  void _showSupervisorSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF15171C),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2C303A),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Bantuan Akses Petugas',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Apabila mengalami kendala masuk atau lupa kode shift, silakan hubungi supervisor operasional di lokasi tugas Anda.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1F26),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF282C36)),
                  ),
                  child: const Column(
                    children: [
                      _SupervisorInfoRow(
                        icon: Icons.person_outline_rounded,
                        label: 'Supervisor',
                        value: 'Dimas Pratama',
                      ),
                      Divider(color: Color(0xFF282C36), height: 20),
                      _SupervisorInfoRow(
                        icon: Icons.phone_outlined,
                        label: 'Hotline Pos',
                        value: '+62 811-2345-6789',
                      ),
                      Divider(color: Color(0xFF282C36), height: 20),
                      _SupervisorInfoRow(
                        icon: Icons.mail_outline_rounded,
                        label: 'Email',
                        value: 'operasional@parve.id',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: const Color(0xFF22252E),
                      foregroundColor: AppColors.textPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      'Tutup',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final isCompact = screenHeight < 700;
    final logoFrameSize = isCompact ? 156.0 : 186.0;

    return Scaffold(
      backgroundColor: const Color(0xFF0C0D10),
      body: Stack(
        children: [
          // Atmospheric Obsidian & Architectural Dial Backdrop
          Positioned.fill(
            child: CustomPaint(
              painter: _LuxuryValetBackdropPainter(
                focalYFraction: isCompact ? 0.36 : 0.38,
              ),
            ),
          ),

          // Foreground Content
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: SlideTransition(
                    position: _slideAnim,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        26,
                        isCompact ? 16 : 22,
                        26,
                        isCompact ? 18 : 26,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. Top-left "Petugas" identity bar
                          _buildTopHeader(),

                          // 2. Centered PARVE Emblem & Editorial Wordmark
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _buildMountedEmblem(logoFrameSize),
                                SizedBox(height: isCompact ? 20 : 28),
                                const Text(
                                  'PARVE',
                                  style: TextStyle(
                                    color: Color(0xFFF7F7F5),
                                    fontSize: 30,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 7.5,
                                    height: 1.0,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  width: 34,
                                  height: 1.5,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0x00E5B964),
                                        Color(0xFFE5B964),
                                        Color(0x00E5B964),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(1),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                const Text(
                                  'Ketepatan di Setiap Serah Terima',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Color(0xFFE6E7EB),
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 14),
                                  child: Text(
                                    'Kelola antrean kendaraan, penempatan slot, dan penyerahan kunci dengan rapi dan presisi.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xFF8C919D),
                                      fontSize: 12.8,
                                      height: 1.5,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // 3. Minimal 3-Column Capability Strip
                          _buildCapabilityStrip(),
                          SizedBox(height: isCompact ? 18 : 24),

                          // 4. Bottom Login & Register Actions
                          _buildPrimaryGoldButton(
                            label: 'Masuk',
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const LoginScreen(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 11),
                          _buildSecondaryOutlineButton(
                            label: 'Daftar Akun Petugas',
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const RegisterScreen(),
                                ),
                              );
                            },
                          ),
                          SizedBox(height: isCompact ? 14 : 18),

                          // Subtle Help Link
                          Center(
                            child: GestureDetector(
                              onTap: () => _showSupervisorSheet(context),
                              behavior: HitTestBehavior.opaque,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                child: Text(
                                  'Kendala akses? Hubungi Supervisor',
                                  style: TextStyle(
                                    color: Color(0xFF6B707D),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Pojok kiri atas: Penanda jelas aplikasi Petugas
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF15171D).withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: const Color(0xFFD8B064).withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 2.5,
                height: 13,
                decoration: BoxDecoration(
                  color: AppColors.goldPrimary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Petugas',
                style: TextStyle(
                  color: Color(0xFFF5F5F2),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),

        // Penyeimbang kanan yang tenang dan tidak ramai
        const Text(
          'VALET SERVICE',
          style: TextStyle(
            color: Color(0xFF565A66),
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 2.0,
          ),
        ),
      ],
    );
  }

  Widget _buildMountedEmblem(double frameSize) {
    return Container(
      width: frameSize,
      height: frameSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          center: Alignment(-0.2, -0.25),
          radius: 0.95,
          colors: [
            Color(0xFF232630),
            Color(0xFF14161C),
            Color(0xFF0E0F13),
          ],
        ),
        border: Border.all(
          color: const Color(0xFFE0B45C).withValues(alpha: 0.34),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE5A93C).withValues(alpha: 0.12),
            blurRadius: 42,
            spreadRadius: 2,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.7),
            blurRadius: 26,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      padding: const EdgeInsets.all(10),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.06),
            width: 1,
          ),
        ),
        padding: const EdgeInsets.all(12),
        child: Image.asset(
          'assets/images/parve_logo.png',
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  Widget _buildCapabilityStrip() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF13151A).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF22252F),
          width: 1,
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            const Expanded(
              child: _CapabilityItem(
                icon: Icons.directions_car_outlined,
                title: 'Antrean',
                subtitle: 'Lobi Drop-Off',
              ),
            ),
            Container(width: 1, color: const Color(0xFF22252F)),
            const Expanded(
              child: _CapabilityItem(
                icon: Icons.grid_view_rounded,
                title: 'Denah Slot',
                subtitle: 'Area Basement',
              ),
            ),
            Container(width: 1, color: const Color(0xFF22252F)),
            const Expanded(
              child: _CapabilityItem(
                icon: Icons.vpn_key_outlined,
                title: 'Serah Terima',
                subtitle: 'Cepat & Aman',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrimaryGoldButton({
    required String label,
    required VoidCallback onTap,
  }) {
    return Container(
      height: 54,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFEBC374),
            Color(0xFFD2A149),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE5A93C).withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: Colors.black.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF141518),
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: Color(0xFF141518),
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryOutlineButton({
    required String label,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      height: 52,
      child: Material(
        color: const Color(0xFF16181E),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF2D303B),
                width: 1.1,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: const TextStyle(
                color: Color(0xFFEBECEF),
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CapabilityItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _CapabilityItem({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          color: const Color(0xFFD9AE5F),
          size: 19,
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: const TextStyle(
            color: Color(0xFFF0F1F4),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: const TextStyle(
            color: Color(0xFF727785),
            fontSize: 10.5,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

class _SupervisorInfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SupervisorInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.goldPrimary, size: 17),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12.5,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// CustomPainter untuk latar belakang obsidian mewah dengan pencahayaan radial lembut
/// dan cincin presisi bergaya instrumen otomotif di belakang emblem PARVE.
class _LuxuryValetBackdropPainter extends CustomPainter {
  final double focalYFraction;

  _LuxuryValetBackdropPainter({this.focalYFraction = 0.38});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * focalYFraction);

    // 1. Base vertical obsidian gradient
    final basePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFF14161B),
          Color(0xFF0E1014),
          Color(0xFF090A0D),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), basePaint);

    // 2. Soft champagne-gold ambient spotlight behind the centered emblem
    final glowRadius = math.max(size.width * 0.72, 260.0);
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFE2B055).withValues(alpha: 0.11),
          const Color(0xFFE2B055).withValues(alpha: 0.03),
          Colors.transparent,
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: glowRadius));
    canvas.drawCircle(center, glowRadius, glowPaint);

    // 3. Precision concentric orbital hairlines (automotive instrument dial aesthetic)
    final ringRadii = [122.0, 168.0, 224.0];
    final ringAlphas = [0.11, 0.06, 0.035];
    for (int i = 0; i < ringRadii.length; i++) {
      final ringPaint = Paint()
        ..color = const Color(0xFFE2B055).withValues(alpha: ringAlphas[i])
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawCircle(center, ringRadii[i], ringPaint);
    }

    // 4. Subtle precision degree ticks on the middle ring
    final tickPaint = Paint()
      ..color = const Color(0xFFE2B055).withValues(alpha: 0.14)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;

    const tickRadius = 122.0;
    for (int deg = 0; deg < 360; deg += 30) {
      final rad = deg * math.pi / 180;
      final isCardinal = deg % 90 == 0;
      final inner = tickRadius - (isCardinal ? 7.0 : 3.5);
      final outer = tickRadius + (isCardinal ? 7.0 : 3.5);
      canvas.drawLine(
        Offset(
          center.dx + inner * math.cos(rad),
          center.dy + inner * math.sin(rad),
        ),
        Offset(
          center.dx + outer * math.cos(rad),
          center.dy + outer * math.sin(rad),
        ),
        tickPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LuxuryValetBackdropPainter oldDelegate) =>
      oldDelegate.focalYFraction != focalYFraction;
}
