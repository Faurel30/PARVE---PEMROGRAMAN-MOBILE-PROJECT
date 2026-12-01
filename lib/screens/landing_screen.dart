import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/app_colors.dart';
import '../models/auth_store.dart';
import 'login_screen.dart';
import 'register_screen.dart';

class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  static const Color _bgDark = Color(0xFF15130F);
  static const Color _gold = Color(0xFFC9A86A);
  static const Color _mutedText = Color(0xFFA29E95);

  final PageController _cardController = PageController(viewportFraction: 0.90);
  int _currentSlide = 0;

  static const List<_ValetPassPreviewData> _slides = [
    _ValetPassPreviewData(
      mallName: 'SUMMARECON MALL BEKASI',
      area: 'THE DOWNTOWN WALK',
      passLabel: 'VALET PASS',
      passCode: 'PV · 01 · BEKASI',
      footerLeft: 'B1 • Zona Valet A-01',
      footerRight: 'Rp5.000/jam',
    ),
    _ValetPassPreviewData(
      mallName: 'GRAND INDONESIA',
      area: 'EAST MALL',
      passLabel: 'VALET PASS',
      passCode: 'PV · 02 · THAMRIN',
      footerLeft: 'P2 • Valet Zone B-04',
      footerRight: 'Rp5.000/jam',
    ),
    _ValetPassPreviewData(
      mallName: 'SENAYAN CITY',
      area: 'LOBI UTAMA',
      passLabel: 'VALET PASS',
      passCode: 'PV · 03 · SENAYAN',
      footerLeft: 'B1 • Blok A-12',
      footerRight: 'Rp5.000/jam',
    ),
  ];

  @override
  void dispose() {
    _cardController.dispose();
    super.dispose();
  }

  void _goToSlide(int index) {
    if (!_cardController.hasClients) return;
    _cardController.animateToPage(
      index,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _openAuthOrMain(BuildContext context, {required bool isRegister}) {
    if (isRegister) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const RegisterScreen()),
      );
      return;
    }

    if (!AuthStore.hasRegisteredAccount) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Anda belum memiliki akun. Silakan daftar akun terlebih dahulu.',
            ),
          ),
        );
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const RegisterScreen()),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.bgPage,
        systemNavigationBarIconBrightness:
            AppColors.isDark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: _bgDark,
        body: Stack(
          children: [
            // Pendaran emas hangat di bagian atas layar
            Positioned(
              top: -140,
              left: -60,
              right: -60,
              child: IgnorePointer(
                child: Container(
                  height: 400,
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment.topCenter,
                      radius: 0.85,
                      colors: [
                        _gold.withValues(alpha: 0.36),
                        _gold.withValues(alpha: 0.10),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _buildHeader(),
                                _buildCardSliderSection(),
                                _buildCopySection(),
                                const SizedBox(height: 18),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  _buildBottomSheet(context, bottomPadding),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 8),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _gold.withValues(alpha: 0.30),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipOval(
              child: Image.asset(
                'assets/images/logo_parve.png',
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'PARVE',
            style: TextStyle(
              fontFamily: 'serif',
              color: Color(0xFFF3EEE4),
              fontSize: 21,
              fontWeight: FontWeight.w500,
              letterSpacing: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardSliderSection() {
    return Column(
      children: [
        const SizedBox(height: 12),
        SizedBox(
          height: 255,
          child: ScrollConfiguration(
            behavior: const _CarouselScrollBehavior(),
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: PageView.builder(
                controller: _cardController,
                clipBehavior: Clip.none,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                itemCount: _slides.length,
                onPageChanged: (index) {
                  setState(() {
                    _currentSlide = index;
                  });
                },
                itemBuilder: (context, index) {
                  final isCurrent = index == _currentSlide;
                  return AnimatedOpacity(
                    opacity: isCurrent ? 1.0 : 0.6,
                    duration: const Duration(milliseconds: 240),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: _Tilted3DValetPass(data: _slides[index]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_slides.length, (index) {
            final isSelected = index == _currentSlide;
            return GestureDetector(
              onTap: () => _goToSlide(index),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: isSelected ? 22 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? _gold
                        : Colors.white.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildCopySection() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(26, 14, 26, 4),
      child: Column(
        children: [
          Text(
            'Parkir tenang.\nPergi tanpa repot.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w700,
              height: 1.2,
              letterSpacing: -0.4,
            ),
          ),
          SizedBox(height: 12),
          Text(
            'Serahkan kunci di lobi utama, pantau durasi parkir,\ndan panggil mobil dalam satu ketukan.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _mutedText,
              fontSize: 12.6,
              height: 1.48,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomSheet(BuildContext context, double bottomPadding) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgPage,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        22,
        24,
        bottomPadding > 0 ? bottomPadding + 6 : 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: AppColors.goldButton,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _openAuthOrMain(context, isRegister: false),
              child: const SizedBox(
                height: 54,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Masuk ke PARVE',
                      style: TextStyle(
                        color: AppColors.onGold,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(width: 8),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 19,
                      color: AppColors.onGold,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Material(
            color: Colors.transparent,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _openAuthOrMain(context, isRegister: true),
              child: SizedBox(
                height: 48,
                child: Center(
                  child: Text(
                    'Daftar akun baru',
                    style: TextStyle(
                      color: AppColors.darkPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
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
}

class _CarouselScrollBehavior extends MaterialScrollBehavior {
  const _CarouselScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.unknown,
      };
}

class _ValetPassPreviewData {
  final String mallName;
  final String area;
  final String passLabel;
  final String passCode;
  final String footerLeft;
  final String footerRight;

  const _ValetPassPreviewData({
    required this.mallName,
    required this.area,
    required this.passLabel,
    required this.passCode,
    required this.footerLeft,
    required this.footerRight,
  });
}

/// Kartu tiket valet digital 3D bergaya logam (brushed metal) dengan tepi emas,
/// bersih tanpa QR code dan tanpa notifikasi/badge hijau.
class _Tilted3DValetPass extends StatelessWidget {
  final _ValetPassPreviewData data;

  const _Tilted3DValetPass({required this.data});

  static const Color _gold = Color(0xFFC9A86A);

  @override
  Widget build(BuildContext context) {
    final transform = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateX(0.28)
      ..rotateY(-0.15)
      ..rotateZ(-0.11);

    return Transform(
      alignment: Alignment.center,
      transform: transform,
      child: AspectRatio(
        aspectRatio: 1.62,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Lapisan ketebalan kartu (tepi emas di bawah)
            Positioned.fill(
              top: 7,
              bottom: -7,
              left: -2,
              right: 2,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF8A6E3E),
                      Color(0xFFD9BC82),
                      Color(0xFF6E5530),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.62),
                      blurRadius: 26,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
              ),
            ),
            // Permukaan kartu logam bersih tanpa QR & tanpa badge hijau
            Positioned.fill(
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _gold.withValues(alpha: 0.72),
                    width: 1.3,
                  ),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF42403B),
                      Color(0xFF2D2B27),
                      Color(0xFF1C1B18),
                    ],
                    stops: [0.0, 0.5, 1.0],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header kartu: PARVE VALET PASS + emblem kecil kanan atas
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'PARVE  ·  ${data.passLabel}',
                          style: const TextStyle(
                            color: _gold,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.6,
                          ),
                        ),
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: ClipOval(
                            child: Image.asset(
                              'assets/images/logo_parve.png',
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    // Nama Mall & Area Lobi
                    Text(
                      data.mallName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFF4F1EB),
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      data.area,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFAFA99E),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.9,
                      ),
                    ),
                    const Spacer(),
                    // Garis tipis emas + info bawah
                    Container(
                      height: 1,
                      color: _gold.withValues(alpha: 0.22),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      data.footerLeft,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFD9D5CC),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
