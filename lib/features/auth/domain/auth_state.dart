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

/// Thrown when the user dismisses the Google account chooser without choosing an account.
class AuthGoogleCancelledException extends AuthOtpException {
  const AuthGoogleCancelledException() : super('');
}

/// Thrown cleanly after triggering `signInWithRedirect` on iOS / standalone Web.
class AuthGoogleRedirectStartedException extends AuthOtpException {
  const AuthGoogleRedirectStartedException() : super('');
}

/// Thrown when an email already belongs to another auth provider (e.g. OTP),
/// carrying the pending Google credential so OTP verification can link it.
class AuthLinkAccountException extends AuthOtpException {
  const AuthLinkAccountException({
    required this.email,
    required this.pendingCredential,
    String message =
        'This email is already registered. Verify with OTP once to link your Google account.',
  }) : super(message);

  final String email;
  final Object? pendingCredential;
}

/// Checks if a user or provider Firestore document is suspended or banned.
/// Returns a clear user-facing error message (including reason if present), or `null` if active.
String? evaluateAccountBlockMessage({
  Map<String, dynamic>? userDoc,
  Map<String, dynamic>? providerDoc,
}) {
  for (final doc in [userDoc, providerDoc]) {
    if (doc == null || doc.isEmpty) continue;
    final status = doc['status']?.toString().trim().toLowerCase() ?? 'active';
    if (status == 'suspended' || status == 'banned') {
      final reason = (doc['suspendedReason'] ??
              doc['banReason'] ??
              doc['blockReason'] ??
              '')
          .toString()
          .trim();
      if (reason.isNotEmpty) {
        return 'Your account is $status: $reason';
      }
      return 'Your account has been $status. Please contact support.';
    }
  }
  return null;
}

/// Validates account block status and User/Provider role consistency before granting access.
/// Returns an error message when blocked or role-mismatched, or `null` when allowed.
String? evaluateAccountAccessDecision({
  required Map<String, dynamic>? userDoc,
  required Map<String, dynamic>? providerDoc,
  required UserRole selectedRole,
}) {
  final blocked = evaluateAccountBlockMessage(
    userDoc: userDoc,
    providerDoc: providerDoc,
  );
  if (blocked != null) return blocked;

  if (userDoc != null && userDoc.isNotEmpty) {
    final existingRole =
        userDoc['role']?.toString().trim().toLowerCase() ?? '';
    final selectedStr =
        selectedRole == UserRole.provider ? 'provider' : 'user';
    if ((existingRole == 'user' || existingRole == 'provider') &&
        existingRole != selectedStr) {
      return existingRole == 'provider'
          ? 'This account is registered as a Provider. Select Provider to continue.'
          : 'This account is registered as a User. Select User to continue.';
    }
  }
  return null;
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
    this.hasRole = true,
    this.hasProviderProfile = false,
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
        hasRole = true,
        hasProviderProfile = false,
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
  final bool hasRole;
  final bool hasProviderProfile;
  final String? companyName;
  final String? rentalCategory;
  final String? gstin;
  final String? avatarPath;

  /// True when onboarding/login succeeded but required role or profile setup is incomplete.
  bool get needsProfileSetup {
    if (!hasRole) return true;
    if (role == UserRole.provider) {
      return companyName == null || companyName!.trim().isEmpty;
    }
    return name.trim().isEmpty && phone.trim().isEmpty;
  }

  factory AppUser.fromMap(
    Map<String, dynamic> data, {
    String? fallbackUid,
    UserRole? fallbackRole,
    Map<String, dynamic>? providerData,
  }) {
    final lastActiveRaw = data['lastActiveRole']?.toString().trim() ?? '';
    final roleRaw = data['role']?.toString().trim() ?? '';
    final effectiveRaw = lastActiveRaw.isNotEmpty ? lastActiveRaw : roleRaw;
    final hasValidRole = effectiveRaw == 'provider' || effectiveRaw == 'user';
    final resolvedRole = effectiveRaw == 'provider'
        ? UserRole.provider
        : (effectiveRaw == 'user'
            ? UserRole.user
            : (fallbackRole ?? UserRole.user));
    final kyc = data['kycStatus']?.toString() ?? 'not_submitted';
    final bizName = providerData?['businessName']?.toString();
    final hasProv = (providerData != null && providerData.isNotEmpty) ||
        (bizName != null && bizName.trim().isNotEmpty);
    final rawAvatar = data['avatar']?.toString().trim() ?? '';
    final rawPhoto = data['photoUrl']?.toString().trim() ?? '';
    final resolvedAvatar = rawAvatar.isNotEmpty
        ? rawAvatar
        : (rawPhoto.isNotEmpty ? rawPhoto : null);

    return AppUser(
      id: data['id']?.toString() ?? data['uid']?.toString() ?? fallbackUid ?? '',
      name: data['name']?.toString() ?? '',
      email: data['email']?.toString() ?? '',
      phone: data['phone']?.toString() ?? '',
      role: resolvedRole,
      verified: kyc == 'verified',
      kycStatus: kyc,
      hasRole: hasValidRole || fallbackRole != null,
      hasProviderProfile: hasProv,
      companyName: bizName,
      rentalCategory: providerData?['category']?.toString(),
      gstin: providerData?['gstin']?.toString(),
      avatarPath: resolvedAvatar,
    );
  }

  AppUser copyWith({
    String? name,
    String? email,
    String? phone,
    UserRole? role,
    bool? verified,
    String? kycStatus,
    bool? hasRole,
    bool? hasProviderProfile,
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
      hasRole: hasRole ?? this.hasRole,
      hasProviderProfile: hasProviderProfile ?? this.hasProviderProfile,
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
    this.isOffline = false,
    this.authToken,
    this.selectedRole = UserRole.user,
    this.currentUser = const AppUser.empty(),
    this.isLoading = false,
    this.isGoogleLoading = false,
    this.avatarBytes,
    this.sessionEndedMessage,
    this.pendingGoogleEmail,
    this.pendingGoogleCredential,
  });

  final bool isInitialized;
  final bool hasSeenOnboarding;
  final bool isAuthenticated;
  final bool isOffline;
  final String? authToken;
  final UserRole selectedRole;
  final AppUser currentUser;
  final bool isLoading;
  final bool isGoogleLoading;
  final List<int>? avatarBytes;
  final String? sessionEndedMessage;
  final String? pendingGoogleEmail;
  final Object? pendingGoogleCredential;

  AuthState copyWith({
    bool? isInitialized,
    bool? hasSeenOnboarding,
    bool? isAuthenticated,
    bool? isOffline,
    String? authToken,
    bool clearAuthToken = false,
    UserRole? selectedRole,
    AppUser? currentUser,
    bool? isLoading,
    bool? isGoogleLoading,
    List<int>? avatarBytes,
    String? sessionEndedMessage,
    bool clearSessionEndedMessage = false,
    String? pendingGoogleEmail,
    Object? pendingGoogleCredential,
    bool clearPendingGoogleLink = false,
  }) {
    return AuthState(
      isInitialized: isInitialized ?? this.isInitialized,
      hasSeenOnboarding: hasSeenOnboarding ?? this.hasSeenOnboarding,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isOffline: isOffline ?? this.isOffline,
      authToken: clearAuthToken ? null : (authToken ?? this.authToken),
      selectedRole: selectedRole ?? this.selectedRole,
      currentUser: currentUser ?? this.currentUser,
      isLoading: isLoading ?? this.isLoading,
      isGoogleLoading: isGoogleLoading ?? this.isGoogleLoading,
      avatarBytes: avatarBytes ?? this.avatarBytes,
      sessionEndedMessage: clearSessionEndedMessage
          ? null
          : (sessionEndedMessage ?? this.sessionEndedMessage),
      pendingGoogleEmail: clearPendingGoogleLink
          ? null
          : (pendingGoogleEmail ?? this.pendingGoogleEmail),
      pendingGoogleCredential: clearPendingGoogleLink
          ? null
          : (pendingGoogleCredential ?? this.pendingGoogleCredential),
    );
  }
}
