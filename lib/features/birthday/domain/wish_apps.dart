/// Apps proposées pour envoyer un vœu, dans l'ordre d'affichage : celles qui
/// écrivent à une personne, jamais celles qui publient ou enregistrent. Les
/// apps de SMS du téléphone s'y ajoutent, quel que soit leur paquet.
const wishAppPackages = [
  'com.whatsapp',
  'com.facebook.orca', // Messenger
  'com.whatsapp.w4b', // WhatsApp Business
  'org.thoughtcrime.securesms', // Signal
  'org.telegram.messenger',
  'org.telegram.messenger.web',
  'com.instagram.android',
  'com.snapchat.android',
  'com.discord',
  'com.viber.voip',
  'com.google.android.apps.dynamite', // Google Chat
  'com.microsoft.teams',
  'com.Slack',
  'io.olvid.messenger',
  'ch.threema.app',
  'im.vector.app', // Element
  'com.tencent.mm', // WeChat
  'jp.naver.line.android',
  'com.kakao.talk',
];
