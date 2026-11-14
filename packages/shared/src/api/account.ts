import type { MyProfile } from "./types";

/** العبارة التي يطلبها الخادم حرفياً لتأكيد الحذف (DeleteMyAccountCommand.ConfirmationPhrase). */
export const DELETE_CONFIRMATION = "احذف حسابي";

/** الشروط والخصوصية إلزاميتان قبل أي شاشة مصادَقة (من يدخل بجوجل/أبل/الهاتف لم يمر بنموذج تسجيل). */
export const needsConsent = (me: Pick<MyProfile, "activeConsents">) =>
  !me.activeConsents.includes("TermsOfService") || !me.activeConsents.includes("PrivacyPolicy");
