import 'package:shared_preferences/shared_preferences.dart';
import '../domain/auth_state.dart';

/// Persisted session snapshot read from [SharedPreferences] on app startup.
class StoredSessionData {
  const StoredSessionData({
    required this.onboardingCompleted,
    required this.isLoggedIn,
    required this.authToken,
    required this.user,
  });

  final bool onboardingCompleted;
  final bool isLoggedIn;
  final String? authToken;
  final AppUser? user;

  bool get hasValidSession =>
      isLoggedIn && authToken != null && authToken!.isNotEmpty && user != null;
}

/// Manages local persistence of onboarding state and cached user metadata.
class SessionStorage {
  static const String keyOnboardingCompleted = 'onboarding_completed';
  static const String keyIsLoggedIn = 'is_logged_in';
  static const String keyAuthToken = 'auth_token';
  static const String keyUserId = 'user_id';
  static const String keyUserName = 'user_name';
  static const String keyUserEmail = 'user_email';
  static const String keyUserPhone = 'user_phone';
  static const String keyUserRole = 'user_role';
  static const String keyCompanyName = 'company_name';
  static const String keyRentalCategory = 'rental_category';
  static const String keyGstin = 'gstin';

  Future<StoredSessionData> readSession() async {
    final prefs = await SharedPreferences.getInstance();
    final onboardingCompleted = prefs.getBool(keyOnboardingCompleted) ?? false;
    final isLoggedIn = prefs.getBool(keyIsLoggedIn) ?? false;
    final token = prefs.getString(keyAuthToken);
    final roleRaw = prefs.getString(keyUserRole);
    final email = prefs.getString(keyUserEmail);
    final uid = prefs.getString(keyUserId);

    if (!isLoggedIn ||
        token == null ||
        token.isEmpty ||
        roleRaw == null ||
        email == null ||
        uid == null ||
        uid.isEmpty) {
      return StoredSessionData(
        onboardingCompleted: onboardingCompleted,
        isLoggedIn: false,
        authToken: null,
        user: null,
      );
    }

    final role = roleRaw == 'provider' ? UserRole.provider : UserRole.user;
    final user = AppUser(
      id: uid,
      name: prefs.getString(keyUserName) ?? '',
      email: email,
      phone: prefs.getString(keyUserPhone) ?? '',
      role: role,
      verified: false,
      companyName: prefs.getString(keyCompanyName),
      rentalCategory: prefs.getString(keyRentalCategory),
      gstin: prefs.getString(keyGstin),
    );

    return StoredSessionData(
      onboardingCompleted: onboardingCompleted,
      isLoggedIn: true,
      authToken: token,
      user: user,
    );
  }

  Future<void> setOnboardingCompleted(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyOnboardingCompleted, value);
  }

  Future<void> saveSession({
    required AppUser user,
    required String token,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyOnboardingCompleted, true);
    await prefs.setBool(keyIsLoggedIn, true);
    await prefs.setString(keyAuthToken, token);
    await prefs.setString(keyUserId, user.id);
    await prefs.setString(keyUserName, user.name);
    await prefs.setString(keyUserEmail, user.email);
    await prefs.setString(keyUserPhone, user.phone);
    await prefs.setString(
      keyUserRole,
      user.role == UserRole.provider ? 'provider' : 'user',
    );
    if (user.companyName != null) {
      await prefs.setString(keyCompanyName, user.companyName!);
    } else {
      await prefs.remove(keyCompanyName);
    }
    if (user.rentalCategory != null) {
      await prefs.setString(keyRentalCategory, user.rentalCategory!);
    } else {
      await prefs.remove(keyRentalCategory);
    }
    if (user.gstin != null) {
      await prefs.setString(keyGstin, user.gstin!);
    } else {
      await prefs.remove(keyGstin);
    }
  }

  /// Clears all persisted authentication & user session keys while preserving
  /// [keyOnboardingCompleted] so returning users land on Login directly.
  Future<void> clearSessionKeepingOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyOnboardingCompleted, true);
    await prefs.remove(keyIsLoggedIn);
    await prefs.remove(keyAuthToken);
    await prefs.remove(keyUserId);
    await prefs.remove(keyUserName);
    await prefs.remove(keyUserEmail);
    await prefs.remove(keyUserPhone);
    await prefs.remove(keyUserRole);
    await prefs.remove(keyCompanyName);
    await prefs.remove(keyRentalCategory);
    await prefs.remove(keyGstin);
  }
}
