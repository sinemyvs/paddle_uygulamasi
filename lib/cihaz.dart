// iPhone ile Android arasında farklı olan sözler ve kayıt bilgileri.
import 'dart:io';

bool get androidMi => Platform.isAndroid;

/// İzin kapalıysa kullanıcıya söylenen ayar yeri ("... bölümünden kamerayı açın").
String get ayarYeri =>
    androidMi ? 'Telefon Ayarlarında Uygulamalar, Sesli Etiket, İzinler bölümünden' : 'iPhone Ayarlarında Sesli Etiket bölümünden';

/// Ölçüm kayıtlarına yazılan cihaz adı.
String get cihazAdi => androidMi ? 'Android' : 'iPhone 15';
