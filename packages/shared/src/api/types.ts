// أنواع مطابقة لـ DTOs الخلفية (Sanad.Application). عميل مكتوب يدوياً — راجع docs/adr/0014.

export type Role =
  | "Beneficiary"
  | "OrganizationRepresentative"
  | "Practitioner"
  | "Coordinator"
  | "ContentManager"
  | "PrivacySecurityOfficer"
  | "SystemAdmin";

export type AudioCategory = "QuranRecitation" | "Dua" | "Adhkar";
export type ConsentType = "TermsOfService" | "PrivacyPolicy" | "SensitiveDataProcessing" | "MarketingCommunication";
export type SignInStage = "Succeeded" | "RequiresPasswordChange" | "RequiresTwoFactorSetup" | "RequiresTwoFactorCode";

export interface AuthResponse {
  userId: string;
  stage: SignInStage;
  isNewUser: boolean;
  accessToken: string | null;
  accessTokenExpiresAtUtc: string | null;
  refreshToken: string | null;
  refreshTokenExpiresAtUtc: string | null;
  ticket: string | null;
}

export interface AuthTokens { accessToken: string; accessTokenExpiresAtUtc: string; refreshToken: string; refreshTokenExpiresAtUtc: string }
export interface TwoFactorSetupInfo { sharedKey: string; authenticatorUri: string }
/** google: مسار الويب (إعادة توجيه). googleNative/apple: دخول الجوال الأصلي برمز هوية (ADR-0019). */
export interface AuthProviders {
  google: boolean;
  captchaEnabled: boolean;
  captchaSiteKey: string | null;
  googleNative: boolean;
  apple: boolean;
  /** معرّف عميل الويب العام — لزر جوجل بضغطة واحدة */
  googleClientId: string | null;
  /** يُقفل في الإنتاج: الحسابات الجديدة بجوجل (وأبل على iOS) فقط */
  emailSignUp: boolean;
  phoneSignIn: boolean;
}
export interface MobileMinVersion { ios: string; android: string; iosStoreUrl: string | null; androidStoreUrl: string | null }

export interface MyProfile {
  id: string;
  email: string | null;
  emailConfirmed: boolean;
  phoneNumber: string | null;
  displayName: string;
  roles: Role[];
  twoFactorEnabled: boolean;
  activeConsents: ConsentType[];
  quietHoursStartHourUtc: number | null;
  quietHoursEndHourUtc: number | null;
}

/** audioUrl للملفات المخزّنة فقط؛ مقاطع YouTube تُعرض بمشغّل مضمَّن. durationSeconds = 0 تعني غير معروفة. */
export interface AudioTrack {
  id: string; title: string; sourceLabel: string; description: string | null; category: AudioCategory; durationSeconds: number;
  audioUrl: string | null; mediaKind: "StoredAudio" | "YouTube"; youTubeVideoId: string | null; sourceUrl: string | null;
}

export interface CatalogMoshaf { id: number; name: string; surahs: number[] }
export interface CatalogReciter { id: number; name: string; moshafs: CatalogMoshaf[] }
export interface CatalogSurah { number: number; name: string; ayahCount: number }
export interface LibraryCatalog {
  surahs: CatalogSurah[]; surahReciters: CatalogReciter[]; ayahReciters: Array<{ id: string; name: string }>;
  adhkar: Array<{ id: number; title: string }>; unavailable: string[]; allowedYouTubeChannels: string[];
}
export interface AudioTrackAdmin extends AudioTrack { isPublished: boolean; publishedAtUtc: string | null }

export interface SharedLink { shortCode: string; publicPath: string }
export interface PublicSharedTrack { shortCode: string; track: AudioTrack }

export interface ConsentStatus { type: ConsentType; accepted: boolean; acceptedVersion: string | null; currentVersion: string; needsReacceptance: boolean; acceptedAtUtc: string | null }
export interface ConsentHistoryItem { type: ConsentType; policyVersion: string; acceptedAtUtc: string; revokedAtUtc: string | null }

export interface UserSummary { id: string; email: string | null; phoneNumber: string | null; displayName: string; roles: Role[]; twoFactorEnabled: boolean; createdAtUtc: string; isDeleted: boolean }
export interface UserPage { items: UserSummary[]; total: number }

export interface AppNotification { id: string; kind: string; title: string; body: string; link: string | null; createdAtUtc: string; isRead: boolean }
export interface UploadedFile { id: string; contentType: string; sizeBytes: number }
