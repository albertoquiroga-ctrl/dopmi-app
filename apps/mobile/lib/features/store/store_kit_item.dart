import 'store_review_amazon_listings.dart';

class StoreKitItem {
  const StoreKitItem({
    required this.id,
    required this.name,
    required this.brand,
    required this.presentation,
    required this.species,
    required this.listing,
    this.position = 0,
  });

  final String id, name, brand, presentation;
  final Set<String> species;
  final StoreReviewAmazonListing listing;
  final int position;

  Uri? get imageUri => listing.imageUri;
}

const storeReviewKitItems = <StoreKitItem>[
  StoreKitItem(
    id: 'kit-dog-collar',
    name: 'Collar ajustable',
    brand: 'Fancy Pets',
    presentation: 'Talla XCH · Cuello de 17 a 30 cm',
    species: {'dog'},
    listing: StoreReviewAmazonListing(
      'B0BVWN7DVR',
      'https://m.media-amazon.com/images/I/51nPgoVArIL._AC_SL1000_.jpg',
      productUrl: 'https://www.amazon.com.mx/dp/B0BVWN7DVR?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=8f34c81f25ac63296160fc6aa75b1fe7&ref_=as_li_ss_tl',
    ),
  ),
  StoreKitItem(
    id: 'kit-dog-leash',
    name: 'Correa fija de cuerda',
    brand: 'Fancy Pets',
    presentation: '1.60 m · Negra · 1 pieza',
    species: {'dog'},
    listing: StoreReviewAmazonListing(
      'B0CZPKZSWJ',
      'https://m.media-amazon.com/images/I/51IrqG4WQvL._AC_SL1000_.jpg',
      productUrl: 'https://www.amazon.com.mx/dp/B0CZPKZSWJ?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=d8b73caa9637f80858dcf03fab13eeba&ref_=as_li_ss_tl',
    ),
  ),
  StoreKitItem(
    id: 'kit-dog-bowls',
    name: 'Platos de acero inoxidable',
    brand: 'LUANMA',
    presentation: '2 platos antideslizantes de 18 cm',
    species: {'dog'},
    listing: StoreReviewAmazonListing(
      'B0D3DTXH6R',
      'https://m.media-amazon.com/images/I/51PvXGJ2KyL._AC_SL1500_.jpg',
      productUrl: 'https://www.amazon.com.mx/dp/B0D3DTXH6R?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=8db9dea30b14fef16d74a722bffa2cdf&ref_=as_li_ss_tl',
    ),
  ),
  StoreKitItem(
    id: 'kit-dog-carrier',
    name: 'Transportadora rígida de doble puerta',
    brand: 'Amazon Basics',
    presentation: '58 × 38 × 33 cm · 1 pieza',
    species: {'dog'},
    listing: StoreReviewAmazonListing(
      'B00OP6SVJW',
      'https://m.media-amazon.com/images/I/71zJAg+iTDL._AC_SL1500_.jpg',
      productUrl: 'https://www.amazon.com.mx/dp/B00OP6SVJW?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=0c5fa97121730628c35f12e622a8bf5b&ref_=as_li_ss_tl',
    ),
  ),
  StoreKitItem(
    id: 'kit-cat-collar',
    name: 'Collar de seguridad',
    brand: 'Nuvuq',
    presentation: 'Ajustable de 17.5 a 26 cm · Broche liberable',
    species: {'cat'},
    listing: StoreReviewAmazonListing(
      'B0D8LZRS6H',
      'https://m.media-amazon.com/images/I/51h67f9CuLL._AC_SL1500_.jpg',
      productUrl: 'https://www.amazon.com.mx/dp/B0D8LZRS6H?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=5ec0b41af0bdf681ff3bec1d52d9ce07&ref_=as_li_ss_tl',
    ),
  ),
  StoreKitItem(
    id: 'kit-cat-bowls',
    name: 'Platos elevados y rascador',
    brand: 'Fancy Pets',
    presentation: '2 platos y 1 rascador de 43 cm',
    species: {'cat'},
    listing: StoreReviewAmazonListing(
      'B0F6GZHJFN',
      'https://m.media-amazon.com/images/I/31DLtgjFZpL._AC_SY300_SX300_QL70_ML2_.jpg',
      productUrl: 'https://www.amazon.com.mx/dp/B0F6GZHJFN?&linkCode=ll2&tag=dopmi0b-20&linkId=a543707af0b8f05a7fa052f0792e37f3&ref_=as_li_ss_tl',
    ),
  ),
  StoreKitItem(
    id: 'kit-cat-carrier',
    name: 'Transportadora rígida de doble puerta',
    brand: 'Amazon Basics',
    presentation: '48 × 32 × 25 cm · 1 pieza',
    species: {'cat'},
    listing: StoreReviewAmazonListing(
      'B00OP6SMCI',
      'https://m.media-amazon.com/images/I/71WgHnZShvL._AC_SL1500_.jpg',
      productUrl: 'https://www.amazon.com.mx/dp/B00OP6SMCI?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=c9524a9d29828b6586a5db04db873b5b&ref_=as_li_ss_tl',
    ),
  ),
  StoreKitItem(
    id: 'kit-cat-litter-box',
    name: 'Arenero abierto con pala',
    brand: 'dognut',
    presentation: '48 × 39 × 13 cm · Bandeja, paredes y pala',
    species: {'cat'},
    listing: StoreReviewAmazonListing(
      'B0DPNLTVGN',
      'https://m.media-amazon.com/images/I/715L2vLxLuL._AC_SL1500_.jpg',
      productUrl: 'https://www.amazon.com.mx/dp/B0DPNLTVGN?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=4e25ac44c7da7542b07df8b1b942dd3e&ref_=as_li_ss_tl',
    ),
  ),
];
