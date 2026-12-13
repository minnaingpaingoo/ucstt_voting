import 'package:curved_navigation_bar/curved_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:ucstt_voting/services/shared_pref.dart';
import 'package:ucstt_voting/user/auth/auth_dialogs.dart';
import 'package:ucstt_voting/user/home.dart';
import 'package:ucstt_voting/user/mobile_app.dart';
import 'package:ucstt_voting/user/profile.dart';
import 'package:ucstt_voting/user/vote.dart';

class BottomNav extends StatefulWidget {
  const BottomNav({super.key});

  @override
  State<BottomNav> createState() => BottomNavState();
}

class BottomNavState extends State<BottomNav> {
  int currentTabIndex = 0;
  String? name;

  late final List<Widget> pages;

  Future<void> _loadUserName() async {
    final fetched = await SharedPreferenceHelper().getUserName();
    if (mounted) {
      setState(() => name = fetched);
    }
  }

  @override
  void initState() {
    super.initState();
    _loadUserName();
    pages = const [Home(), Vote(), Profile()];
  }

  void _toggleTheme(bool currentlyDark) {
    MobileApp.themeModeNotifier.value =
        currentlyDark ? ThemeMode.light : ThemeMode.dark;
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final screenHeight = MediaQuery.of(context).size.height;
    final navBarHeight = (screenHeight * 0.075).clamp(50.0, 65.0);
    final navBg =
        isDarkMode ? const Color(0xFFF9A825) : const Color(0xFF0f3460);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: navBg,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
        ),
        title: Text(
          'Hello, ${name ?? 'Guest'}',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
            letterSpacing: 0.4,
          ),
        ),
        actions: [
          IconButton(
            tooltip:
                isDarkMode ? 'Switch to Light Mode' : 'Switch to Dark Mode',
            icon: Icon(
              isDarkMode ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
              color: Colors.white,
            ),
            onPressed: () => _toggleTheme(isDarkMode),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: TextButton.icon(
              onPressed: () {
                if (name == null) {
                  UserAuthDialogs.showLoginDialog(
                    context,
                    onAuthChanged: _loadUserName,
                  );
                } else {
                  UserAuthDialogs.confirmAndLogout(context);
                }
              },
              icon: Icon(
                name == null ? Icons.login_rounded : Icons.logout_rounded,
                size: 18,
                color: Colors.white,
              ),
              label: Text(
                name == null ? 'Login' : 'Logout',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              style: TextButton.styleFrom(
                backgroundColor: Colors.white12,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: CurvedNavigationBar(
        color: navBg,
        height: navBarHeight,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        animationDuration: const Duration(milliseconds: 450),
        onTap: (int index) => setState(() => currentTabIndex = index),
        items: const [
          Icon(Icons.home_outlined, color: Colors.white, size: 26),
          Icon(Icons.how_to_vote_outlined, color: Colors.white, size: 26),
          Icon(Icons.person_outline, color: Colors.white, size: 26),
        ],
      ),
      body: IndexedStack(
        index: currentTabIndex,
        children: pages,
      ),
    );
  }
}
