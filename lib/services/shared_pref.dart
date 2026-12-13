import 'package:shared_preferences/shared_preferences.dart';

class SharedPreferenceHelper{
  static String userIdKey        = "USERKEY";
  static String userNameKey      = "USERNAMEKEY";
  static String userEmailKey     = "USEREMAILKEY";
  static String userClassNameKey = "USERCLASSNAMEKEY";
  // ── First-launch flag ────────────────────────────────────────────────────
  static const String onboardKey = "HAS_SEEN_ONBOARD";

  // ── User data ────────────────────────────────────────────────────────────

  Future<bool> saveUserId(String getUserId) async{
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.setString(userIdKey, getUserId);
  }

  Future<bool> saveUserName(String getUserName) async{
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.setString(userNameKey, getUserName);
  }

  Future<bool> saveUserEmail(String getUserEmail) async{
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.setString(userEmailKey, getUserEmail);
  }

  Future<bool> saveUserClassName(String getUserClassName) async{
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.setString(userClassNameKey, getUserClassName);
  }

  Future<String?> getUserId() async{
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString(userIdKey);
  }

  Future<String?> getUserName() async{
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString(userNameKey);
  }

  Future<String?> getUserEmail() async{
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString(userEmailKey);
  }

  Future<String?> getUserClassName() async{
    SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getString(userClassNameKey);
  }

  Future<void> clearUserData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(SharedPreferenceHelper.userIdKey);
    await prefs.remove(SharedPreferenceHelper.userNameKey);
    await prefs.remove(SharedPreferenceHelper.userEmailKey);
    await prefs.remove(SharedPreferenceHelper.userClassNameKey);
    // Note: onboardKey is NOT cleared on logout — once seen, always seen.
  }

  // ── Onboard flag ─────────────────────────────────────────────────────────

  /// Persist that the user has completed the onboarding slides.
  Future<bool> saveHasSeenOnboard() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setBool(onboardKey, true);
  }

  /// Returns [true] if the user has already seen the onboarding slides.
  Future<bool> getHasSeenOnboard() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(onboardKey) ?? false;
  }
}