/// Interface texts (Hebrew), months, default categories.
library;

import 'config.dart';

const appName = 'ניהול תקציב';
const appVersion = '2.10.0';

const months = <int, String>{
  1: 'ינואר', 2: 'פברואר', 3: 'מרץ', 4: 'אפריל', 5: 'מאי', 6: 'יוני',
  7: 'יולי', 8: 'אוגוסט', 9: 'ספטמבר', 10: 'אוקטובר', 11: 'נובמבר', 12: 'דצמבר',
};

const firstYear = 2026;
const firstMonth = 11;

String monthLabel(int year, int month) => '${months[month]} $year';

const shortMonths = <int, String>{
  1: 'ינו׳', 2: 'פבר׳', 3: 'מרץ', 4: 'אפר׳', 5: 'מאי', 6: 'יוני',
  7: 'יולי', 8: 'אוג׳', 9: 'ספט׳', 10: 'אוק׳', 11: 'נוב׳', 12: 'דצמ׳',
};

String shortMonth(int year, int month) => '${shortMonths[month]} ${(year % 100).toString().padLeft(2, '0')}';

/// Extra tabs created at the start (fixed ids, renamable).
const defaultTabs = <(String, String, String)>[
  ('tab_def_savings', 'חיסכון', 'savings'),
  ('tab_def_furniture', 'ריהוט הבית מכסף החתונה', 'list'),
];

/// Categories created at the start (fixed ids: two devices that start
/// at the same time create the same ones, with no duplicates).
const defaultIncomes = <(String, String)>[('def_inc_1', 'משכורת 1'), ('def_inc_2', 'משכורת 2')];

const defaultExpenses = <String>[
  'שכירות', 'חשמל', 'מים', 'ארנונה', 'קניות', 'NordVPN', 'Crunchyroll',
  'Google One', 'ESET', 'החזר הלוואה לבנק', 'בילויים', 'הוצאות אחרות 2',
  'מעשר', 'וועד בית', 'ChatGPT', 'Claude',
];

/// Editable labels (titles and total rows).
const labelKeys = ['incomes_title', 'expenses_title', 'total_income', 'total_expenses', 'available',
  'tab_month', 'tab_annual', 'tab_charts'];

const kTexts = <String, String>{
  // editable labels
  'incomes_title': 'משכורות נטו שהתקבלו',
  'expenses_title': 'הוצאות',
  'total_income': 'סך המשכורות נטו',
  'total_expenses': 'סך ההוצאות שהוזנו',
  'available': 'יתרה פנויה לחיסכון',
  'tab_month': 'תצוגה חודשית',
  'tab_annual': 'סיכום שנתי',
  'tab_charts': 'גרפים',
  'nav_tabs': 'לשוניות',
  // theme
  'theme_dark': 'מצב כהה',
  'theme_light': 'מצב בהיר',
  'today': 'החודש הנוכחי',
  // העברה לחיסכון
  'btn_to_savings': 'העברה לחיסכון',
  'to_savings_title': 'העברה לחיסכון – {m}',
  'to_savings_msg': 'הסכום שהועבר לחיסכון החודש.\nהיתרה הפנויה בחודש: {a}\nשדה ריק מבטל את ההעברה.',
  'to_savings_done': 'הועבר לחיסכון: {a}',
  'to_savings_left': 'נשאר אחרי ההעברה: {a}',
  // tabs
  'm_tabs': 'ניהול לשוניות',
  'tab_new': 'לשונית חדשה',
  'tab_new_name': 'שם הלשונית',
  'tab_kind_title': 'סוג הלשונית',
  'tab_kind_savings': 'חיסכון חודשי (סכום שהועבר בכל חודש)',
  'tab_kind_list': 'רשימת הוצאות / הכנסות (עם סכום התחלתי)',
  'tab_kind_savings_short': 'חיסכון חודשי',
  'tab_kind_list_short': 'רשימה',
  'tab_rename': 'שינוי שם',
  'tab_up': 'הזזה למעלה',
  'tab_down': 'הזזה למטה',
  'tab_delete': 'מחיקה לצמיתות',
  'tab_delete_confirm': 'מחיקה לצמיתות של הלשונית «{n}» ושל כל השורות שלה ({c} שורות).\nהיא תימחק גם במכשירים האחרים.\n\nכדי לאשר, יש להקליד: מחק',
  'tab_none': 'אין עדיין לשוניות.',
  'tab_export': 'ייצוא הלשונית ל־Excel',
  'tab_fixed_info': 'אפשר לשנות כאן גם את השמות של הלשוניות הקבועות.',
  'start_amount': 'סכום התחלתי',
  'start_hint': 'למשל הכסף שהתקבל בחתונה. אפשר להשאיר ריק.',
  'sav_start_hint': 'חיסכון שהיה קיים לפני החודש הראשון. אפשר להשאיר ריק.',
  'sav_include': 'להוסיף אוטומטית גם את כל היתרה הפנויה של כל חודש',
  'sav_intro': 'בכל חודש: הסכום שהועבר לחיסכון. אפשר להקליד אותו כאן, או בכפתור «העברה לחיסכון» בתצוגה החודשית.',
  'col_available_month': 'יתרה פנויה',
  'col_saved': 'הועבר לחיסכון',
  'col_cumulative': 'מצטבר',
  'sav_total': 'סך כל החיסכון',
  'list_intro': 'כל שורה נשמרת מיד. היתרה = הסכום ההתחלתי + כניסות − הוצאות.',
  'col_date': 'תאריך',
  'col_desc': 'תיאור / חנות',
  'col_amount': 'סכום',
  'dir_out': 'הוצאה',
  'dir_in': 'כניסה',
  'list_total_in': 'סך הכניסות',
  'list_total_out': 'סך ההוצאות',
  'list_balance': 'יתרה',
  'list_empty': 'עדיין אין שורות.',
  'list_add': 'הוספת שורה',
  'list_edit': 'עריכת שורה',
  'rc_title': 'קבלה / חשבונית',
  'rc_camera': 'צילום',
  'rc_gallery': 'בחירת תמונה',
  'rc_replace': 'החלפה',
  'rc_remove': 'הסרה',
  'rc_view': 'הצגת הקבלה',
  'rc_error': 'לא ניתן לפתוח את התמונה',
  'rc_none': 'לא צורפה תמונה (לא חובה)',
  'rc_close': 'סגירה',
  'rc_pdf': 'בחירת PDF',
  'rc_pdf_big': 'הקובץ גדול מדי (עד 5 מ״ב). אפשר לצרף צילום מסך של החשבונית.',
  'rc_pdf_bad': 'הקובץ אינו PDF תקין',
  'rc_share': 'שיתוף / פתיחה באפליקציה אחרת',
  'bad_date': 'התאריך אינו תקין (למשל 15/03/2027).',
  'date_hint': 'יום/חודש/שנה (לא חובה)',
  'row_delete_q': 'למחוק את השורה של {a}?',
  // charts
  'ch_title': 'גרפים – {m}',
  'ch_hint': 'הגרפים מתעדכנים לפי החודש שנבחר בתצוגה החודשית.',
  'ch_only_budget': 'הגרפים כוללים רק את המשכורות וההוצאות של התצוגה החודשית. הלשוניות (חיסכון, ריהוט הבית וכו׳) אינן נכללות.',
  'ch_monthly': 'חודשי',
  'ch_yearly': 'שנתי',
  'ch_by_cat_month': 'הוצאות לפי קטגוריה – {m}',
  'ch_by_cat_year': 'הוצאות לפי קטגוריה – שנת {y}',
  'ch_month_summary': 'הכנסות מול הוצאות – {m}',
  'ch_year_months': 'הכנסות והוצאות לפי חודש – שנת {y}',
  'ch_no_exp_year': 'אין הוצאות בשנה זו.',
  'ch_prev_year': 'השנה הקודמת',
  'ch_next_year': 'השנה הבאה',
  'ch_by_cat': 'הוצאות לפי קטגוריה',
  'ch_no_exp': 'אין הוצאות בחודש זה.',
  'ch_months': 'הכנסות והוצאות – 12 חודשים',
  'ch_income': 'הכנסות',
  'ch_expenses': 'הוצאות',
  'ch_available': 'יתרה פנויה',
  'ch_cat_time': 'קטגוריה לאורך זמן',
  'ch_total': 'סה״כ',
  'ch_period': 'הכנסות והוצאות בתקופה',
  'ch_savings': 'חיסכון מצטבר',
  'ch_used': 'נוצל',
  'ch_left': 'נשאר',
  // general
  'ok': 'אישור', 'cancel': 'ביטול', 'yes': 'כן', 'no': 'לא', 'close': 'סגירה', 'save': 'שמירה',
  'error': 'שגיאה',
  'available_note': 'היתרה היא סכום מחושב (הכנסות פחות הוצאות) ולא חיסכון שהועבר בפועל. תא ריק נחשב לאפס.',
  'once_note': 'מנוי שנתי או חשבון לכמה חודשים: יש להזין את הסכום פעם אחת, בחודש התשלום.',
  'plus_hint': 'אפשר לחבר ישירות בשדה (למשל 1200+350) או להשתמש במחשבון.',
  'invalid': 'ערך לא תקין',
  'archived_suffix': ' (בארכיון)',
  // menu
  'm_categories': 'ניהול קטגוריות',
  'm_annual': 'סיכום שנתי',
  'm_copy': 'העתקת סכומים לחודשים הבאים',
  'm_export_month': 'ייצוא החודש ל־Excel',
  'm_export_period': 'ייצוא הסיכום ל־Excel',
  'm_sync_now': 'סנכרון עכשיו',
  'm_logout': 'יציאה מהחשבון',
  'm_about': 'אודות',
  'about': 'גרסה $appVersion\nהנתונים נשמרים במכשיר ומסונכרנים בין המכשירים של המשפחה.',
  'about_offline': 'גרסה $appVersion\nהנתונים נשמרים במכשיר זה בלבד, ללא חיבור לאינטרנט.\nמומלץ לייצא מדי פעם ל־Excel כגיבוי.',
  // sync
  's_local': 'ללא סנכרון (התוכנה לא חוברה עדיין ל־Firebase)',
  's_ok': 'מסונכרן',
  's_syncing': 'מסנכרן…',
  's_pending': 'שינויים ממתינים לשליחה',
  's_offline': 'אין חיבור לאינטרנט – השינויים יישלחו כשהחיבור יחזור',
  's_denied': 'אין הרשאה: יש לאשר את כתובת הדוא״ל, או שהכתובת אינה מורשית',
  's_error': 'שגיאת סנכרון',
  's_last': 'סנכרון אחרון: ',
  // sign-in
  'l_title': 'כניסה',
  'l_email': 'כתובת דוא״ל',
  'l_password': 'סיסמה',
  'l_signin': 'כניסה',
  'l_signup': 'יצירת חשבון',
  'l_forgot': 'שכחתי סיסמה',
  'l_intro': 'יש להיכנס עם כתובת הדוא״ל של המשפחה. בפעם הראשונה בוחרים «יצירת חשבון» ובוחרים סיסמה.',
  'l_not_allowed': 'הכתובת הזאת אינה מורשית לתקציב הזה.',
  'l_reset_sent': 'נשלח דוא״ל לאיפוס הסיסמה.',
  'l_verify_title': 'אישור כתובת הדוא״ל',
  'l_verify_text': 'נשלח דוא״ל לאישור הכתובת {e}.\nיש ללחוץ על הקישור שבו (כדאי לבדוק גם בתיקיית הספאם), ואז ללחוץ כאן על «אישרתי».',
  'l_verified': 'אישרתי',
  'l_resend': 'שליחה מחדש',
  'l_still_not': 'הכתובת עדיין לא אושרה. יש ללחוץ על הקישור בדוא״ל.',
  'l_sent': 'הדוא״ל נשלח שוב.',
  'e_credentials': 'כתובת או סיסמה שגויה.',
  'e_exists': 'כבר קיים חשבון עם הכתובת הזאת. יש לבחור «כניסה».',
  'e_weak': 'הסיסמה קצרה מדי (לפחות 6 תווים).',
  'e_many': 'יותר מדי ניסיונות. יש לנסות שוב בעוד כמה דקות.',
  'e_network': 'אין חיבור לאינטרנט.',
  'e_unknown': 'אירעה שגיאה: ',
  // months
  'prev': 'החודש הקודם',
  'next': 'החודש הבא',
  'pick_month': 'בחירת חודש',
  'calc': 'מחשבון',
  'n_items': '{n} רכישות',
  // מחשבון
  'c_intro': 'כל רכישה נרשמת בנפרד. הסכום של «{c}» בחודש זה הוא סך כל הרכישות.',
  'c_day': 'יום',
  'c_store': 'חנות',
  'c_stores': 'חנויות',
  'c_stores_hint': 'לחיצה על חנות מציגה את הרכישות שנעשו בה החודש.',
  'c_add_store': 'הוספת חנות',
  'c_store_name': 'שם החנות',
  'c_store_exists': 'החנות כבר קיימת ברשימה.',
  'c_rename_store': 'שינוי שם החנות',
  'c_rename_store_msg': 'השם ישתנה גם בכל הרכישות הקודמות ובאפליקציית הקניות.',
  'c_remove_store': 'הסרה מהרשימה',
  'c_remove_store_q': 'להסיר את «{s}» מרשימת החנויות?\nהרכישות שכבר נעשו בה יישארו.',
  'c_store_empty': 'אין רכישות בחנות זו החודש.',
  'c_n_purchases': '{n} רכישות',
  'c_by_store': 'סה״כ לפי חנות',
  'c_no_store': 'ללא חנות',
  'c_from_courses': 'נוסף מאפליקציית הקניות',
  'c_note': 'תיאור (לא חובה)',
  'c_amount': 'סכום',
  'c_add': 'הוספה',
  'c_save_edit': 'שמירת השינוי',
  'c_cancel_edit': 'ביטול עריכה',
  'c_edit': 'עריכה',
  'c_delete': 'מחיקה',
  'c_total': 'סה״כ',
  'c_empty': 'עדיין אין רכישות.',
  'c_need_amount': 'יש להזין סכום.',
  'c_previous': 'סכום שהוזן לפני השימוש במחשבון',
  'c_delete_q': 'למחוק את הרכישה של {a}?',
  'c_no_day': 'ללא יום',
  // categories
  'k_title': 'ניהול קטגוריות',
  'k_incomes': 'הכנסות',
  'k_expenses': 'הוצאות',
  'k_labels': 'כותרות וסיכומים',
  'k_add': 'הוספה',
  'k_new': 'שם הקטגוריה החדשה',
  'k_rename': 'שינוי שם',
  'k_up': 'הזזה למעלה',
  'k_down': 'הזזה למטה',
  'k_archive': 'העברה לארכיון',
  'k_unarchive': 'החזרה מהארכיון',
  'k_delete': 'מחיקה לצמיתות',
  'k_exists': 'כבר קיימת קטגוריה בשם הזה.',
  'k_empty': 'יש להזין שם.',
  'k_delete_confirm': 'מחיקה לצמיתות של «{n}» ושל כל הסכומים שלה.\nפעולה זו אינה ניתנת לביטול, והיא תימחק גם במכשירים האחרים.\n\nכדי לאשר, יש להקליד: מחק',
  'k_delete_word': 'מחק',
  'k_delete_wrong': 'המילה לא הוקלדה נכון. דבר לא נמחק.',
  'k_drag_hint': 'כדי לשנות את הסדר: לחיצה ארוכה על השורה וגרירה למקום החדש (או גרירה מיידית בעזרת הסמל ⠿).',
  'tab_drag_hint': 'כדי לשנות את סדר הלשוניות: לחיצה ארוכה על הלשונית וגרירה למקום החדש.',
  'k_archive_info': 'קטגוריה בארכיון אינה מוצגת בחודשים חדשים, אך הסכומים שכבר הוזנו נשמרים ונכללים בסיכומים.',
  'k_label_hint': 'שדה ריק מחזיר את השם המקורי: «{d}»',
  // summary
  'a_title': 'סיכום שנתי',
  'a_calendar': 'שנה קלנדרית',
  'a_period': '12 חודשים',
  'a_from': 'החל מ־',
  'a_note': 'הסיכום מבוסס על הסכומים שהוזנו בלבד ואינו תחזית לחודשים עתידיים. חודש ריק נחשב לאפס.',
  'a_total': 'סה״כ לתקופה',
  'a_by_cat': 'סך ההוצאות לפי קטגוריה',
  'a_period_label': '{a} עד {b}',
  // copy
  'p_title': 'העתקת סכומים לחודשים הבאים',
  'p_months': 'מספר החודשים להעתקה:',
  'p_months_n': '{n} חודשים',
  'p_month_1': 'חודש אחד',
  'p_intro': 'העתקה מ־{a} אל {b}:',
  'p_range': '{a} עד {b}',
  'p_incomes': 'הכנסות',
  'p_expenses': 'הוצאות',
  'p_do': 'העתקה',
  'p_nothing': 'לא נבחר סכום להעתקה.',
  'p_conflict': 'ב־{b} כבר קיימים סכומים אחרים עבור:\n{items}\n\nלהחליף אותם?',
  'p_more': '... ועוד {n}',
  'p_replace': 'החלפה',
  'p_keep': 'לשמור את הקיימים',
  'p_done': 'הועתקו {n} סכומים אל {b}.',
  'del_amount': 'מחיקת הסכום',
  'del_done': 'הסכום של «{c}» נמחק.',
  'undo': 'ביטול',
  'p_items_note': 'יועתק הסכום הכולל בלבד, ללא פירוט הרכישות.',
  // export
  'x_done': 'הקובץ נשמר:\n{p}',
  'x_failed': 'הייצוא נכשל: ',
};

String t(String key, [Map<String, String> args = const {}]) {
  var s = kTexts[key] ?? key;
  args.forEach((k, v) => s = s.replaceAll('{$k}', v));
  return s;
}
