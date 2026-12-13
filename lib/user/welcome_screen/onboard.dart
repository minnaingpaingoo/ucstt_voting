import 'package:flutter/material.dart';
import 'package:ucstt_voting/services/shared_pref.dart';
import 'content_model.dart';


class Onboard extends StatefulWidget {
  const Onboard({super.key});

  @override
  State<Onboard> createState() => _OnboardState();
}

class _OnboardState extends State<Onboard> {
  int currentIndex = 0;
  late PageController _controller;

  @override
  void initState() {
    _controller = PageController(initialPage: 0);
    super.initState();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    // Responsive image height: 45 % of screen, clamped 280–420 px
    final imageHeight = (size.height * 0.45).clamp(280.0, 420.0);

    return Scaffold(
      // SafeArea protects against notches and home-indicator on all devices
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: contents.length,
                onPageChanged: (int index) {
                  setState(() => currentIndex = index);
                },
                itemBuilder: (_, i) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                    child: Column(
                      children: [
                        // Responsive image
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.asset(
                            contents[i].image,
                            height: imageHeight,
                            width: size.width,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          contents[i].title,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Poppin',
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          contents[i].description,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            fontFamily: 'Poppin',
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            // Page indicator dots
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  contents.length,
                  (index) => _buildDot(index),
                ),
              ),
            ),

            // CTA button — gold gradient style
            Padding(
              padding: EdgeInsets.fromLTRB(
                  32, 0, 32, MediaQuery.of(context).padding.bottom + 24),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0f3460), Color(0xFF16213e)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0f3460).withValues(alpha: 0.4),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () async {
                        if (currentIndex == contents.length - 1) {
                          // Mark onboarding done — won't show again on next launch
                          await SharedPreferenceHelper().saveHasSeenOnboard();
                          if (!context.mounted) return;
                          Navigator.pushReplacementNamed(context, '/download');
                          return;
                        }
                        _controller.nextPage(
                          duration: const Duration(milliseconds: 350),
                          curve: Curves.easeInOut,
                        );
                      },
                      child: Center(
                        child: Text(
                          currentIndex == contents.length - 1
                              ? '✨  Get Started'
                              : 'Next  →',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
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

  Widget _buildDot(int index) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(right: 6),
      height: 8,
      width: currentIndex == index ? 22 : 8,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        color: currentIndex == index
            ? const Color(0xFF0f3460)
            : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
      ),
    );
  }
}