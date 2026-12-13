enum UserRole { user, provider }

/// Registration details carried into OTP verification during Sign Up.
class PendingRegistrationData {
  const PendingRegistrationData({
    required this.fullName,
    required this.email,
    required this.phone,
    required this.role,
    this.companyName,
    this.rentalCategory,
    this.gstin,
  });

  final String fullName;
  final String email;
  final String phone;
  final UserRole role;
  final String? companyName;
  final String? rentalCategory;
  final String? gstin;

  Map<String, dynamic> toJson() => {
        'fullName': fullName,
        'phone': phone,
        if (companyName != null) 'companyName': companyName,
        if (rentalCategory != null) 'rentalCategory': rentalCategory,
        if (gstin != null) 'gstin': gstin,
      };
}

/// Typed exception thrown when OTP / Auth operations fail.
class AuthOtpException implements Exception {
  const AuthOtpException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    this.verified = false,
    this.kycStatus = 'not_submitted',
    this.companyName,
    this.rentalCategory,
    this.gstin,
    this.avatarPath,
  });

  const AppUser.empty({this.role = UserRole.user})
      : id = '',
        name = '',
        email = '',
        phone = '',
        verified = false,
        kycStatus = 'not_submitted',
        companyName = null,
        rentalCategory = null,
        gstin = null,
        avatarPath = null;

  final String id;
  final String name;
  final String email;
  final String phone;
  final UserRole role;
  final bool verified;
  final String kycStatus;
  final String? companyName;
  final String? rentalCategory;
  final String? gstin;
  final String? avatarPath;

  factory AppUser.fromMap(
    Map<String, dynamic> data, {
    String? fallbackUid,
    UserRole? fallbackRole,
    Map<String, dynamic>? providerData,
  }) {
    final roleRaw = data['role']?.toString();
    final resolvedRole = roleRaw == 'provider'
        ? UserRole.provider
        : (roleRaw == 'user' ? UserRole.user : (fallbackRole ?? UserRole.user));
    final kyc = data['kycStatus']?.toString() ?? 'not_submitted';
    return AppUser(
      id: data['id']?.toString() ?? fallbackUid ?? '',
      name: data['name']?.toString() ?? '',
      email: data['email']?.toString() ?? '',
      phone: data['phone']?.toString() ?? '',
      role: resolvedRole,
      verified: kyc == 'verified',
      kycStatus: kyc,
      companyName: providerData?['businessName']?.toString(),
      rentalCategory: providerData?['category']?.toString(),
      gstin: providerData?['gstin']?.toString(),
      avatarPath: data['avatar']?.toString(),
    );
  }

  AppUser copyWith({
    String? name,
    String? email,
    String? phone,
    UserRole? role,
    bool? verified,
    String? kycStatus,
    String? companyName,
    String? rentalCategory,
    String? gstin,
    String? avatarPath,
    bool clearAvatar = false,
  }) {
    return AppUser(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      role: role ?? this.role,
      verified: verified ?? this.verified,
      kycStatus: kycStatus ?? this.kycStatus,
      companyName: companyName ?? this.companyName,
      rentalCategory: rentalCategory ?? this.rentalCategory,
      gstin: gstin ?? this.gstin,
      avatarPath: clearAvatar ? null : (avatarPath ?? this.avatarPath),
    );
  }
}

class AuthState {
  const AuthState({
    this.isInitialized = false,
    this.hasSeenOnboarding = false,
    this.isAuthenticated = false,
    this.authToken,
    this.selectedRole = UserRole.user,
    this.currentUser = const AppUser.empty(),
    this.isLoading = false,
    this.avatarBytes,
  });

  final bool isInitialized;
  final bool hasSeenOnboarding;
  final bool isAuthenticated;
  final String? authToken;
  final UserRole selectedRole;
  final AppUser currentUser;
  final bool isLoading;
  final List<int>? avatarBytes;

  AuthState copyWith({
    bool? isInitialized,
    bool? hasSeenOnboarding,
    bool? isAuthenticated,
    String? authToken,
    bool clearAuthToken = false,
    UserRole? selectedRole,
    AppUser? currentUser,
    bool? isLoading,
    List<int>? avatarBytes,
  }) {
    return AuthState(
      isInitialized: isInitialized ?? this.isInitialized,
      hasSeenOnboarding: hasSeenOnboarding ?? this.hasSeenOnboarding,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      authToken: clearAuthToken ? null : (authToken ?? this.authToken),
      selectedRole: selectedRole ?? this.selectedRole,
      currentUser: currentUser ?? this.currentUser,
      isLoading: isLoading ?? this.isLoading,
      avatarBytes: avatarBytes ?? this.avatarBytes,
    );
  }
}
