import 'package:flutter/material.dart';
import '../theme/colors.dart';

class PhoneFrame extends StatelessWidget {
  final Widget child;

  const PhoneFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // On mobile devices or narrow screens, render directly full-screen
    if (screenSize.width <= 500) {
      return child;
    }

    // On Desktop / Web wide screens, wrap in realistic mobile phone viewport
    return Scaffold(
      backgroundColor: isDark
          ? MizanColors.webOuterBackdropDark
          : const Color(0xFFEBE6DC),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          child: Container(
            constraints: const BoxConstraints(
              maxWidth: 430,
              maxHeight: 900,
            ),
            decoration: BoxDecoration(
              color: isDark ? MizanColors.desertNightBg : MizanColors.desertSandBg,
              borderRadius: BorderRadius.circular(44),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF333D35)
                    : const Color(0xFFD4CCBD),
                width: 3.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.12),
                  blurRadius: 40,
                  spreadRadius: 2,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(40),
              child: Stack(
                children: [
                  child,
                  // Subtle top notch/speaker hint for authentic phone look on PC
                  Positioned(
                    top: 8,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        width: 110,
                        height: 5,
                        decoration: BoxDecoration(
                          color: (isDark
                                  ? Colors.white
                                  : Colors.black)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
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
    );
  }
}
