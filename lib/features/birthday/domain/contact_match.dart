import 'package:an_ki/core/text/text_folding.dart';
import 'package:an_ki/features/birthday/domain/contact_link.dart';

/// Contact du répertoire au nom d'une personne, avec ses numéros.
typedef ContactCandidate = ({
  String name,
  List<({String number, bool mobile, bool primary})> phones,
});

/// Vrai quand [contactName] est le nom complet [fullName], aux majuscules,
/// accents, tirets et ordre des mots près (« MARTIN Léa »). Un prénom seul ne
/// désigne pas « Léa Martin » : mieux vaut ne rien relier que se tromper.
bool isSameName(String fullName, String contactName) {
  final name = _words(fullName);
  return name.isNotEmpty && name == _words(contactName);
}

String _words(String name) =>
    (foldForMatching(name).split(' ')..sort()).join(' ').trim();

/// Liaison à créer d'après les contacts du même nom ([isSameName]). Elle sert
/// d'abord à écrire : un mobile passe avant le numéro par défaut du
/// répertoire, qui vaut pour les appels et peut être un fixe. Null sans
/// numéro, ou quand deux homonymes en ont de différents.
ContactLink? linkFromContacts(List<ContactCandidate> candidates) {
  ContactLink? link;
  for (final (:name, :phones) in candidates) {
    if (phones.isEmpty) continue;
    final phone =
        phones.where((phone) => phone.mobile && phone.primary).firstOrNull ??
        phones.where((phone) => phone.mobile).firstOrNull ??
        phones.where((phone) => phone.primary).firstOrNull ??
        phones.first;
    if (link == null) {
      link = ContactLink(number: phone.number, contactName: name);
    } else if (_line(link.number) != _line(phone.number)) {
      return null;
    }
  }
  return link;
}

/// Fin du numéro, la même avec ou sans indicatif (« 06 12… », « +33 6 12… »).
String _line(String number) {
  final digits = number.replaceAll(RegExp(r'\D'), '');
  return digits.length <= 9 ? digits : digits.substring(digits.length - 9);
}
