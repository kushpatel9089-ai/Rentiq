/// Centralized numeric, duration, and configuration constants across Rentiq.
abstract final class AppConstants {
  static const String appVersion = '1.0.27';

  // Auth & OTP
  static const int otpLength = 5;
  static const int otpResendSeconds = 30;
  static const Duration otpExpiryDuration = Duration(minutes: 5);

  // Dashboard & Promotions
  static const Duration onboardingAutoAdvanceDuration = Duration(seconds: 3);
  static const Duration carouselAutoAdvanceDuration = Duration(seconds: 3);
  static const Duration saleCountdownDuration = Duration(
    hours: 4,
    minutes: 32,
    seconds: 15,
  );

  // Provider Listings & Wallet
  static const int maxProductPhotos = 8;
  static const int minWithdrawalAmount = 500;
  static const double gstRate = 0.18;
}
