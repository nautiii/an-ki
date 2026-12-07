import 'package:an_ki/features/books/domain/isbn.dart';

/// L'adresse où Decitre sert peut-être la couverture du livre [isbn] (un
/// ISBN-13), à vérifier : sans couverture, son serveur d'images répond une
/// erreur (403). Null quand [isbn] n'est pas un ISBN-13 de livre : la valeur
/// entre dans le chemin.
///
/// Non documentée : le serveur d'images des fiches de decitre.fr, une JPEG
/// d'environ 360 × 500 px (60 à 85 Ko), la couverture de l'édition
/// française, là où la BnF et Google n'en ont pas (D18). Le segment avant
/// l'image (`x`) tient la place du nom du livre sur le site, que le serveur
/// ignore.
String? decitreCoverUrl(String isbn) {
  if (!isBookIsbn(isbn)) return null;
  return Uri.https(_host, '/image/x/$isbn-475x500-1.jpg').toString();
}

const _host = 'products-images.di-static.com';
