export const ar = {
  app: { name: "سند", tagline: "رفيق السكينة اليومي — مجاني بالكامل" },
  nav: {
    ruqyah: "الرقية والتحصين",
    library: "المكتبة الصوتية",
    favorites: "المفضلة",
    account: "حسابي",
    staff: "الإدارة",
    login: "دخول",
    logout: "خروج",
  },
  // الأبواب الرئيسية في الويب وتطبيق Flutter — وما بعد «|» هو الاسم في وضع التمويه
  // أبواب تصميم v2 (الويب والتطبيق): اليوم، الرقية، استمع — والاسم البديل بعد | للوضع المتحفّظ
  doors: {
    today: "اليوم",
    ruqyah: "الرقية|وِردي",
    listen: "استمع",
    sakina: "سكينة",
    awareness: "الوعي",
  },
  audioCategory: { QuranRecitation: "تلاوات", Dua: "أدعية", Adhkar: "أذكار" },
  role: {
    Beneficiary: "مستفيد",
    OrganizationRepresentative: "ممثل جهة",
    Practitioner: "مقدّم خدمة",
    Coordinator: "منسق",
    ContentManager: "مدير محتوى",
    PrivacySecurityOfficer: "مسؤول الخصوصية والأمن",
    SystemAdmin: "مدير النظام",
  },
  consent: {
    TermsOfService: "شروط الاستخدام",
    PrivacyPolicy: "سياسة الخصوصية",
    SensitiveDataProcessing: "معالجة البيانات الحساسة (ملاحظاتك للمختص)",
    MarketingCommunication: "تذكير يومي اختياري (دعاء/آية اليوم)",
  },
  common: {
    loading: "جارٍ التحميل…",
    retry: "إعادة المحاولة",
    save: "حفظ",
    cancel: "إلغاء",
    back: "رجوع",
    send: "إرسال",
    error: "حدث خطأ",
    empty: "لا شيء هنا بعد",
    free: "سند مجانية بالكامل، لا اشتراكات ولا خدمات مدفوعة.",
  },
} as const;
