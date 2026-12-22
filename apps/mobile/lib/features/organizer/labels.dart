import '../../l10n/generated/strings.dart';
import 'entry.dart';

extension OrganizerLabels on Strings {
  String label(String ar, String en, String sv) =>
      switch (localeName.split('_').first) {
        'ar' => ar,
        'sv' => sv,
        _ => en,
      };
  String get repeatLabel => label('التكرار', 'Repeat', 'Upprepa');
  String get alertLabel => label('وقت التنبيه', 'Alert', 'Avisering');
  String get snoozeLabel => label(
    'ذكّرني بعد ١٠ دقائق',
    'Remind me in 10 minutes',
    'Påminn om 10 minuter',
  );
  String get dateHint => label(
    'تاريخ فقط، بدون تنبيه. أضف ساعة للتذكير.',
    'Date only. Add a time for a reminder.',
    'Endast datum. Lägg till en tid för en påminnelse.',
  );
  String get expired => label(
    'وقت التنبيه مضى. عدّل الوقت أو احفظ بدون تنبيه.',
    'Alert time has passed. Change it or save without an alert.',
    'Tiden har passerat. Ändra den eller spara utan avisering.',
  );
  String get keep =>
      label('حفظ بدون تنبيه', 'Save without alert', 'Spara utan avisering');
  String get manualHint => label(
    'اكتب المعلومة أولاً أو أضفها هنا',
    'Enter an item',
    'Skriv en post',
  );
  String get repeatHint => label(
    'يُجدول التطبيق حتى ٣٢ مرة قادمة ويجدّدها عند فتحه. إكمال العنصر يوقف التكرار.',
    'Up to 32 occurrences are scheduled ahead and refreshed when you open the app. Completing the item stops repeats.',
    'Upp till 32 tillfällen planeras och fylls på när du öppnar appen. Markera som klar för att stoppa serien.',
  );
  String series(Frequency f) => switch (f) {
    Frequency.once => label('مرة واحدة', 'Once', 'En gång'),
    Frequency.daily => label('يومياً', 'Daily', 'Dagligen'),
    Frequency.weekly => label('أسبوعياً', 'Weekly', 'Varje vecka'),
    Frequency.quarterly => label(
      "كل ثلاثة أشهر",
      "Every 3 months",
      "Var tredje månad",
    ),
    Frequency.monthly => label('شهرياً', 'Monthly', 'Varje månad'),
  };
  String lead(int minutes) => switch (minutes) {
    10 => label('قبل ١٠ دقائق', '10 minutes before', '10 minuter före'),
    60 => label('قبل ساعة', '1 hour before', '1 timme före'),
    1440 => label('قبل ٢٤ ساعة', '24 hours before', '24 timmar före'),
    _ => label('وقت الموعد', 'At the scheduled time', 'Vid angiven tid'),
  };
}
