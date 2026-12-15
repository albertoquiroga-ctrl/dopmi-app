final _amazonImageSize = RegExp(r'\._AC_SL([0-9]{1,4})_\.jpg$');

/// Requests a smaller rendition from Amazon's image host.
Uri storeAmazonImageAtSize(Uri uri, int maxPixels) {
  if (uri.scheme != 'https' ||
      uri.authority != 'm.media-amazon.com' ||
      uri.hasQuery ||
      uri.hasFragment ||
      !uri.path.startsWith('/images/I/')) {
    return uri;
  }
  final size = _amazonImageSize.firstMatch(uri.path);
  if (size == null || int.parse(size[1]!) <= maxPixels) return uri;
  return uri.replace(
    path: uri.path.replaceRange(
      size.start,
      size.end,
      '._AC_SL${maxPixels}_.jpg',
    ),
  );
}

/// Amazon México metadata. Remote destinations are resolved only on tap.
class StoreReviewAmazonListing {
  const StoreReviewAmazonListing(
    this.asin,
    this.imageUrl, {
    required this.productUrl,
  });

  const StoreReviewAmazonListing.remote(this.asin, this.imageUrl)
    : productUrl = '';

  final String asin;
  final String imageUrl;
  // Keep the complete product URL supplied by Amazon SiteStripe.
  final String productUrl;

  static const _affiliateTag = 'dopmi0b-20';
  static const _siteStripeParameters = {'linkCode', 'tag', 'linkId', 'ref_'};
  static final _siteStripeValue = RegExp(r'^[A-Za-z0-9_-]+$');

  static final _productPath = RegExp(r'^/dp/([A-Z0-9]{10})$');
  static final _imagePath = RegExp(
    r'^/images/I/[A-Za-z0-9._+%-]+\.(jpg|png|webp)$',
  );

  Uri? get imageUri => imageUriFor(imageUrl);

  static Uri? imageUriFor(String imageUrl) {
    final uri = Uri.tryParse(imageUrl);
    if (uri == null ||
        uri.toString() != imageUrl ||
        uri.scheme != 'https' ||
        uri.authority != 'm.media-amazon.com' ||
        uri.hasQuery ||
        uri.hasFragment ||
        !_imagePath.hasMatch(uri.path)) {
      return null;
    }
    return uri;
  }

  Uri? get productUri {
    final uri = Uri.tryParse(productUrl);
    // url_launcher serializes this Uri again. Reject input that would change.
    if (uri == null ||
        uri.toString() != productUrl ||
        imageUri == null ||
        asinForProductUri(uri) != asin) {
      return null;
    }
    return uri;
  }

  /// Identifies a product only for a valid Amazon México SiteStripe link.
  static String? asinForProductUri(Uri uri) {
    final asin = _productPath.firstMatch(uri.path)?.group(1);
    if (asin == null ||
        uri.scheme != 'https' ||
        uri.authority != 'www.amazon.com.mx' ||
        uri.hasFragment) {
      return null;
    }

    // The supplied SiteStripe fields are plain tokens. Reject escapes before
    // reading decoded parameters, including escapes with invalid UTF-8.
    if (uri.query.contains('%')) return null;
    final parameters = uri.queryParametersAll;
    // SiteStripe can emit "?&". Ignore that one empty segment for validation
    // only; leave the original query intact when returning the URI.
    final query = uri.query.startsWith('&')
        ? uri.query.substring(1)
        : uri.query;
    if (query.split('&').length != parameters.length ||
        !_siteStripeParameters.every(parameters.containsKey) ||
        parameters.keys.any(
          (name) => name != 'th' && !_siteStripeParameters.contains(name),
        ) ||
        parameters.values.any(
          (values) =>
              values.length != 1 || !_siteStripeValue.hasMatch(values.single),
        ) ||
        parameters['tag']!.single != _affiliateTag ||
        (parameters['th']?.single ?? '1') != '1') {
      return null;
    }
    return asin;
  }
}

// The key is the DopMi presentation ID. The image and ASIN come from the
// same Amazon product page. Only these presentations appear in the app.
const storeReviewAmazonListings = <String, StoreReviewAmazonListing>{
  'campi-canpro-max-0-20000': StoreReviewAmazonListing(
    'B0GP21TN2X',
    'https://m.media-amazon.com/images/I/71LdxDbEXLL.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0GP21TN2X?&linkCode=ll2&tag=dopmi0b-20&linkId=e296b431c3c66167a7a6b978870090fa&ref_=as_li_ss_tl',
  ),
  'purina-mainstay-0-15000': StoreReviewAmazonListing(
    'B01N0AFP1R',
    'https://m.media-amazon.com/images/I/71jLGSLzuFL.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B01N0AFP1R?&linkCode=ll2&tag=dopmi0b-20&linkId=cc953b9bddd9998f506b8e4a05a46fff&ref_=as_li_ss_tl',
  ),
  'apawpacho-adult-0-15000': StoreReviewAmazonListing(
    'B0F83WG68D',
    'https://m.media-amazon.com/images/I/612cyuPHn8L.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0F83WG68D?&linkCode=ll2&tag=dopmi0b-20&linkId=d5658f9e06be60375e9cc29b4148877a&ref_=as_li_ss_tl',
  ),
  'pedigree-high-protein-0-18000': StoreReviewAmazonListing(
    'B09V3K7SKQ',
    'https://m.media-amazon.com/images/I/61mO5ZrCSOL.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B09V3K7SKQ?&linkCode=ll2&tag=dopmi0b-20&linkId=ba457b7f9f2aa0c1aa8045f9a5b7d7d8&ref_=as_li_ss_tl',
  ),
  'cat-chow-adult-0-1500': StoreReviewAmazonListing(
    'B097XQQBDL',
    'https://m.media-amazon.com/images/I/71BqU5ScrQL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B097XQQBDL?&linkCode=ll2&tag=dopmi0b-20&linkId=386a1db4d7f4ea89b0ac0c749733eb55&ref_=as_li_ss_tl',
  ),
  'cat-chow-adult-0-3000': StoreReviewAmazonListing(
    'B097XRCRDH',
    'https://m.media-amazon.com/images/I/71qDe6jwlxL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B097XRCRDH?&linkCode=ll2&tag=dopmi0b-20&linkId=362eaf469db823835c08a0b6f81f1713&ref_=as_li_ss_tl',
  ),
  'cat-chow-adult-1-1500': StoreReviewAmazonListing(
    'B0153UWJGE',
    'https://m.media-amazon.com/images/I/71-MQy0e+vL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153UWJGE?&linkCode=ll2&tag=dopmi0b-20&linkId=a259c7e62e7205d9450b6dd4665eba2c&ref_=as_li_ss_tl',
  ),
  'cat-chow-adult-1-3000': StoreReviewAmazonListing(
    'B0153UWKJ0',
    'https://m.media-amazon.com/images/I/714ys1cvCRL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153UWKJ0?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=36722733a939120270adf1da70ffab2a&ref_=as_li_ss_tl',
  ),
  'cat-chow-adult-2-9000': StoreReviewAmazonListing(
    'B0153UWLJO',
    'https://m.media-amazon.com/images/I/71IdZvYsTjL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153UWLJO?&linkCode=ll2&tag=dopmi0b-20&linkId=78219d7ddeeb348d8974c8bf60f038f2&ref_=as_li_ss_tl',
  ),
  'cat-chow-delimix-0-1500': StoreReviewAmazonListing(
    'B01MXDQOS4',
    'https://m.media-amazon.com/images/I/71C6zi7XPKL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B01MXDQOS4?&linkCode=ll2&tag=dopmi0b-20&linkId=e901d2e8be8689f77e028ea5f14e5550&ref_=as_li_ss_tl',
  ),
  'cat-chow-delimix-0-15000': StoreReviewAmazonListing(
    'B01N5YFF78',
    'https://m.media-amazon.com/images/I/71k3WFk77CL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B01N5YFF78?&linkCode=ll2&tag=dopmi0b-20&linkId=380af0706c5def9196c5a89fa3f2ab20&ref_=as_li_ss_tl',
  ),
  'cat-chow-indoor-0-1500': StoreReviewAmazonListing(
    'B0153UWNME',
    'https://m.media-amazon.com/images/I/617TkN+x8YL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153UWNME?&linkCode=ll2&tag=dopmi0b-20&linkId=71661cf21a9129d3368215762b268d47&ref_=as_li_ss_tl',
  ),
  'cat-chow-indoor-0-3000': StoreReviewAmazonListing(
    'B01N7OR8S2',
    'https://m.media-amazon.com/images/I/71kK7296WgL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B01N7OR8S2?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=3c15a36b6e361997e144f3a371566058&ref_=as_li_ss_tl',
  ),
  'cat-chow-indoor-0-9000': StoreReviewAmazonListing(
    'B01N6NE3LG',
    'https://m.media-amazon.com/images/I/51TFun2nynL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B01N6NE3LG?&linkCode=ll2&tag=dopmi0b-20&linkId=3c8a61f27e19f32b49be11620a53542b&ref_=as_li_ss_tl',
  ),
  'cat-chow-kitten-0-1500': StoreReviewAmazonListing(
    'B0153UWGGW',
    'https://m.media-amazon.com/images/I/61XCW4DR2mL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153UWGGW?&linkCode=ll2&tag=dopmi0b-20&linkId=0ddbee1dd9113f8727cdbb42ca25a6e4&ref_=as_li_ss_tl',
  ),
  'cat-chow-kitten-0-500': StoreReviewAmazonListing(
    'B0153UWHLG',
    'https://m.media-amazon.com/images/I/71D0OkFPqhL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153UWHLG?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=34052b85748ef7fd51422a8e2be97cf6&ref_=as_li_ss_tl',
  ),
  'cat-chow-sterilised-0-1500': StoreReviewAmazonListing(
    'B07S9GVX4Z',
    'https://m.media-amazon.com/images/I/71AEXUvp8PL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B07S9GVX4Z?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=ae77ab02a5b6b125e9b9081fd9466d2e&ref_=as_li_ss_tl',
  ),
  'dog-chow-indoor-0-10000': StoreReviewAmazonListing(
    'B0CDYN96S7',
    'https://m.media-amazon.com/images/I/71RmbWYLRJL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0CDYN96S7?&linkCode=ll2&tag=dopmi0b-20&linkId=f9fc3a8463658bf97cf2edd8ece7188f&ref_=as_li_ss_tl',
  ),
  'dog-chow-medium-large-0-2000': StoreReviewAmazonListing(
    'B0153V7ZAI',
    'https://m.media-amazon.com/images/I/91Zldvm-LKL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153V7ZAI?&linkCode=ll2&tag=dopmi0b-20&linkId=bb163dded6f5284a894465d69f4de79c&ref_=as_li_ss_tl',
  ),
  'dog-chow-medium-large-0-25000': StoreReviewAmazonListing(
    'B0153V80DE',
    'https://m.media-amazon.com/images/I/51ZmV+EHVaL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153V80DE?&linkCode=ll2&tag=dopmi0b-20&linkId=8be68a7747a1e01c58d987be5658afda&ref_=as_li_ss_tl',
  ),
  'dog-chow-medium-large-0-4000': StoreReviewAmazonListing(
    'B01N90S22X',
    'https://m.media-amazon.com/images/I/61gJaW0BHNL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B01N90S22X?&linkCode=ll2&tag=dopmi0b-20&linkId=c71f4726eaa58b87e6d65fa079fb4b27&ref_=as_li_ss_tl',
  ),
  'dog-chow-medium-large-0-7500': StoreReviewAmazonListing(
    'B0153V7ZTO',
    'https://m.media-amazon.com/images/I/61Ms+R0bV0L._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153V7ZTO?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=50fcfe4c5d5410abde623f66ed4f68ca&ref_=as_li_ss_tl',
  ),
  'dog-chow-mini-0-25000': StoreReviewAmazonListing(
    'B01MSIRNCV',
    'https://m.media-amazon.com/images/I/61ss3zv02bL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B01MSIRNCV?&linkCode=ll2&tag=dopmi0b-20&linkId=f2194f1e09f38ee4755a137983f7ebd2&ref_=as_li_ss_tl',
  ),
  'dog-chow-mini-0-4000': StoreReviewAmazonListing(
    'B0153V7XMS',
    'https://m.media-amazon.com/images/I/81vraNUpjTL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153V7XMS?&linkCode=ll2&tag=dopmi0b-20&linkId=ece18330d8109d2a4f7586401ecb7988&ref_=as_li_ss_tl',
  ),
  'dog-chow-mini-0-7500': StoreReviewAmazonListing(
    'B01N30FXOM',
    'https://m.media-amazon.com/images/I/61kJVg0urJL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B01N30FXOM?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=6cbbe17a1a9c7a383016f5b7cef13303&ref_=as_li_ss_tl',
  ),
  'dog-chow-senior-0-10000': StoreReviewAmazonListing(
    'B0CDYFTVS9',
    'https://m.media-amazon.com/images/I/61vUwW+33DL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0CDYFTVS9?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=f5b90f69bab9e27ad35762338f8cae69&ref_=as_li_ss_tl',
  ),
  'dog-chow-senior-0-7500': StoreReviewAmazonListing(
    'B0HNXRCY6V',
    'https://m.media-amazon.com/images/I/61X+zsjbRuL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0HNXRCY6V?&linkCode=ll2&tag=dopmi0b-20&linkId=52a7510fa542339d894449684dbcd5cd&ref_=as_li_ss_tl',
  ),
  'excellent-dog-0-1500': StoreReviewAmazonListing(
    'B0CGYLJP6C',
    'https://m.media-amazon.com/images/I/41eFTnsq4LL._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0CGYLJP6C?&linkCode=ll2&tag=dopmi0b-20&linkId=aa22b9b394b15371b2660a6ab5cd65d2&ref_=as_li_ss_tl',
  ),
  'excellent-dog-0-20000': StoreReviewAmazonListing(
    'B0153V4FSS',
    'https://m.media-amazon.com/images/I/51+AJH9rgnL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153V4FSS?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=37ba44de0de1f493ab8a0cd067e42b99&ref_=as_li_ss_tl',
  ),
  'excellent-dog-0-4000': StoreReviewAmazonListing(
    'B0153V4E8Y',
    'https://m.media-amazon.com/images/I/61MsbGv5FNL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153V4E8Y?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=e9221ea1c825bc985443f7a4eb555eec&ref_=as_li_ss_tl',
  ),
  'ganador-adult-0-20000': StoreReviewAmazonListing(
    'B0CXYTC8WM',
    'https://m.media-amazon.com/images/I/61IkerBql0L._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0CXYTC8WM?&linkCode=ll2&tag=dopmi0b-20&linkId=368c7a2c2724a7e055840a5dec5de134&ref_=as_li_ss_tl',
  ),
  'gatina-adult-0-15000': StoreReviewAmazonListing(
    'B0D363LYFK',
    'https://m.media-amazon.com/images/I/71BwrM7qYHL._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0D363LYFK?&linkCode=ll2&tag=dopmi0b-20&linkId=a3b58041b6331d366b0eb19155f997e2&ref_=as_li_ss_tl',
  ),
  'gatina-adult-0-3000': StoreReviewAmazonListing(
    'B0D363J9RV',
    'https://m.media-amazon.com/images/I/61OIOKo1VhL._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0D363J9RV?&linkCode=ll2&tag=dopmi0b-20&linkId=96982b7ea459a0a52dfad40ac8c65d59&ref_=as_li_ss_tl',
  ),
  'gatina-adult-0-9000': StoreReviewAmazonListing(
    'B087F5L54Q',
    'https://m.media-amazon.com/images/I/71SvkbQq+lL._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B087F5L54Q?&linkCode=ll2&tag=dopmi0b-20&linkId=634effd06319f8a670599088ad4a595a&ref_=as_li_ss_tl',
  ),
  'hills-prescription-diet-id-0-1810': StoreReviewAmazonListing(
    'B00AN6LTEC',
    'https://m.media-amazon.com/images/I/71Y+c+xuNOL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B00AN6LTEC?&linkCode=ll2&tag=dopmi0b-20&linkId=95ca940339cea6edeb78cdf178cdd3f5&ref_=as_li_ss_tl',
  ),
  'kirkland-mature-dog-0-18100': StoreReviewAmazonListing(
    'B077M4LJ8Z',
    'https://m.media-amazon.com/images/I/61Q05Je3OxL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B077M4LJ8Z?&linkCode=ll2&tag=dopmi0b-20&linkId=a46f3d06b93572b79ca423cb8583aae9&ref_=as_li_ss_tl',
  ),
  'kirkland-natures-domain-0-15870': StoreReviewAmazonListing(
    'B07BCQNR3N',
    'https://m.media-amazon.com/images/I/31EhZFcptML.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B07BCQNR3N?&linkCode=ll2&tag=dopmi0b-20&linkId=0e72843c1b16b2172da4a3f2028457ed&ref_=as_li_ss_tl',
  ),
  'nucan-adult-0-25000': StoreReviewAmazonListing(
    'B07NLKSWRD',
    'https://m.media-amazon.com/images/I/41Pv9rfcxtL._AC_SL750_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B07NLKSWRD?&linkCode=ll2&tag=dopmi0b-20&linkId=fb4634b85d0ff8aaced9025998518a65&ref_=as_li_ss_tl',
  ),
  'nupec-adult-small-0-2000': StoreReviewAmazonListing(
    'B0153V49XO',
    'https://m.media-amazon.com/images/I/51GzI9iM+FL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153V49XO?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=5eab969b44a2a0ee0dd30a401b418063&ref_=as_li_ss_tl',
  ),
  'nupec-adult-small-0-8000': StoreReviewAmazonListing(
    'B0153V4AOM',
    'https://m.media-amazon.com/images/I/61o4s2qPP3L._AC_SL1215_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153V4AOM?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=899f833f6472cc48c07dd7c79451e7d2&ref_=as_li_ss_tl',
  ),
  'nupec-kitten-0-1500': StoreReviewAmazonListing(
    'B07PTVHQC6',
    'https://m.media-amazon.com/images/I/61ErFe-KdPL._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B07PTVHQC6?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=d56e655b00b620a06d0ad78063b83920&ref_=as_li_ss_tl',
  ),
  'nupec-puppy-small-0-2000': StoreReviewAmazonListing(
    'B0153V47YU',
    'https://m.media-amazon.com/images/I/51k6mawMGIL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153V47YU?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=f33737b31e85432a761ae77754338b60&ref_=as_li_ss_tl',
  ),
  'nupec-puppy-small-0-8000': StoreReviewAmazonListing(
    'B0153V48QC',
    'https://m.media-amazon.com/images/I/51k6mawMGIL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153V48QC?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=9b89aa70d17898ba015ca4da864ee64e&ref_=as_li_ss_tl',
  ),
  'pedigree-adult-0-20000': StoreReviewAmazonListing(
    'B0BVP3889G',
    'https://m.media-amazon.com/images/I/71L0F8lD3KL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0BVP3889G?&linkCode=ll2&tag=dopmi0b-20&linkId=c2db6efefe32fcca4af9604e2ab0cd21&ref_=as_li_ss_tl',
  ),
  'pedigree-adult-bundle-0-32000': StoreReviewAmazonListing(
    'B0G7LC9T95',
    'https://m.media-amazon.com/images/I/51t8lBvPtDL._AC_SL1001_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0G7LC9T95?&linkCode=ll2&tag=dopmi0b-20&linkId=75c4a9dc1eb21835109f4db176a0e99c&ref_=as_li_ss_tl',
  ),
  'pedigree-high-protein-0-10000': StoreReviewAmazonListing(
    'B0CYV545ZP',
    'https://m.media-amazon.com/images/I/71mmDUkthVL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0CYV545ZP?&linkCode=ll2&tag=dopmi0b-20&linkId=d92b3f0f55ab8cf2fecb1f3af7a75c0d&ref_=as_li_ss_tl',
  ),
  'pedigree-mini-0-10000': StoreReviewAmazonListing(
    'B00DUAMJDS',
    'https://m.media-amazon.com/images/I/71rwhsMeCiL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B00DUAMJDS?&linkCode=ll2&tag=dopmi0b-20&linkId=7251f9a0bd1b1a1d7569cf6f3bfe2dcb&ref_=as_li_ss_tl',
  ),
  'pedigree-mini-0-20000': StoreReviewAmazonListing(
    'B0B4V2VYCS',
    'https://m.media-amazon.com/images/I/71H5QZdRtwL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0B4V2VYCS?&linkCode=ll2&tag=dopmi0b-20&linkId=6fc38b25d52b87b9c9c5110490237a61&ref_=as_li_ss_tl',
  ),
  'pedigree-mini-0-4000': StoreReviewAmazonListing(
    'B075N82QHJ',
    'https://m.media-amazon.com/images/I/71-Jjp7WJPL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B075N82QHJ?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=69b681adb031126e193731d1229a78ed&ref_=as_li_ss_tl',
  ),
  'pro-plan-cat-0-1500': StoreReviewAmazonListing(
    'B0CFRVSV91',
    'https://m.media-amazon.com/images/I/51BBz-+slfL._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0CFRVSV91?&linkCode=ll2&tag=dopmi0b-20&linkId=81ee0970f7b800e16283fb920265e58d&ref_=as_li_ss_tl',
  ),
  'pro-plan-cat-0-3000': StoreReviewAmazonListing(
    'B01MAUH50T',
    'https://m.media-amazon.com/images/I/61xYYXa5s9L._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B01MAUH50T?&linkCode=ll2&tag=dopmi0b-20&linkId=9019b1803401441c4bcacab19e408fb4&ref_=as_li_ss_tl',
  ),
  'pro-plan-cat-0-7500': StoreReviewAmazonListing(
    'B07G1QWY54',
    'https://m.media-amazon.com/images/I/71J4GIs1h5L._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B07G1QWY54?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=b8f65e173b4139fb4bd72b926334a518&ref_=as_li_ss_tl',
  ),
  'pro-plan-cat-senior-0-3000': StoreReviewAmazonListing(
    'B01MCRHUAW',
    'https://m.media-amazon.com/images/I/61ao0GehQiL._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B01MCRHUAW?&linkCode=ll2&tag=dopmi0b-20&linkId=a7c25f2a9079546e7e2cc909e8eae772&ref_=as_li_ss_tl',
  ),
  'pro-plan-dog-medium-0-17500': StoreReviewAmazonListing(
    'B07KJ89948',
    'https://m.media-amazon.com/images/I/51SUaMKjehL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B07KJ89948?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=89add76c49a6bdbc7c027c595314cfef&ref_=as_li_ss_tl',
  ),
  'pro-plan-dog-medium-0-3000': StoreReviewAmazonListing(
    'B0153V0NS4',
    'https://m.media-amazon.com/images/I/61HmNgqM1TL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0153V0NS4?&linkCode=ll2&tag=dopmi0b-20&linkId=15609c0da03e09ce4aab811067e760c3&ref_=as_li_ss_tl',
  ),
  'pro-plan-dog-medium-0-7500': StoreReviewAmazonListing(
    'B076CK8PFS',
    'https://m.media-amazon.com/images/I/519DmZF5o0L._AC_SL1080_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B076CK8PFS?&linkCode=ll2&tag=dopmi0b-20&linkId=3ea01e3d8ce8d20c835b86ada631b73a&ref_=as_li_ss_tl',
  ),
  'pro-plan-dog-medium-0-9500': StoreReviewAmazonListing(
    'B0F7SHYY47',
    'https://m.media-amazon.com/images/I/71mwZJ0X1wL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0F7SHYY47?&linkCode=ll2&tag=dopmi0b-20&linkId=92c0204bc13bcece3a6c88df7c319895&ref_=as_li_ss_tl',
  ),
  'pro-plan-dog-small-0-1000': StoreReviewAmazonListing(
    'B076CK7XPH',
    'https://m.media-amazon.com/images/I/51cjmdqIoeL._AC_SL1080_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B076CK7XPH?&linkCode=ll2&tag=dopmi0b-20&linkId=9ecd5651a8f7f51d071e6ed697ff5f06&ref_=as_li_ss_tl',
  ),
  'pro-plan-dog-small-0-3500': StoreReviewAmazonListing(
    'B07FYYM42Y',
    'https://m.media-amazon.com/images/I/51fIQEQI1CL._AC_SL1200_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B07FYYM42Y?&linkCode=ll2&tag=dopmi0b-20&linkId=db0497baa79da9a7a7446b1ed8dd23b4&ref_=as_li_ss_tl',
  ),
  'pro-plan-dog-small-0-7500': StoreReviewAmazonListing(
    'B076CK7XPQ',
    'https://m.media-amazon.com/images/I/61F3vHb2g2L._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B076CK7XPQ?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=d60ea75ac80a824c5f6b30a799ba2ef1&ref_=as_li_ss_tl',
  ),
  'pro-plan-dog-small-0-9500': StoreReviewAmazonListing(
    'B0F7SQX7HL',
    'https://m.media-amazon.com/images/I/71e-aiJhbgL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0F7SQX7HL?&linkCode=ll2&tag=dopmi0b-20&linkId=37d61fc8d48d81cf03a54bf2c40c8be5&ref_=as_li_ss_tl',
  ),
  'pro-plan-sensitive-medium-0-17500': StoreReviewAmazonListing(
    'B0BTJZQ7S4',
    'https://m.media-amazon.com/images/I/61IlWfBom1L._AC_SL1241_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0BTJZQ7S4?&linkCode=ll2&tag=dopmi0b-20&linkId=8767a5ae1ccb202c0c827076f8fe01fa&ref_=as_li_ss_tl',
  ),
  'pro-plan-sensitive-medium-0-3000': StoreReviewAmazonListing(
    'B077NGZXTF',
    'https://m.media-amazon.com/images/I/71wR0Ic8naL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B077NGZXTF?&linkCode=ll2&tag=dopmi0b-20&linkId=3abee666a9a67e5ab2d216b1ff8f5718&ref_=as_li_ss_tl',
  ),
  'pro-plan-sensitive-small-0-1000': StoreReviewAmazonListing(
    'B077S5L25B',
    'https://m.media-amazon.com/images/I/41kevVnzmML._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B077S5L25B?&linkCode=ll2&tag=dopmi0b-20&linkId=b8f5efee9fa4b22a6c276df3c76273ce&ref_=as_li_ss_tl',
  ),
  'pro-plan-sensitive-small-0-3000': StoreReviewAmazonListing(
    'B077NHM1BV',
    'https://m.media-amazon.com/images/I/71JfAPRffQL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B077NHM1BV?&linkCode=ll2&tag=dopmi0b-20&linkId=5367575d0b79f4d314a5c275e5cd9cc6&ref_=as_li_ss_tl',
  ),
  'pro-plan-sensitive-small-0-7500': StoreReviewAmazonListing(
    'B077NH1XNB',
    'https://m.media-amazon.com/images/I/51naJ2K4VZL._AC_SL1000_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B077NH1XNB?&linkCode=ll2&tag=dopmi0b-20&linkId=5fbde888046817523caf52158f7b2956&ref_=as_li_ss_tl',
  ),
  'pro-plan-sensitive-small-0-9500': StoreReviewAmazonListing(
    'B0F7SVFMLZ',
    'https://m.media-amazon.com/images/I/717dDN6xywL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0F7SVFMLZ?&linkCode=ll2&tag=dopmi0b-20&linkId=225712ad311a89898aeec83e1f3de1f2&ref_=as_li_ss_tl',
  ),
  'pro-plan-sterilised-0-7500': StoreReviewAmazonListing(
    'B09GYSKD6B',
    'https://m.media-amazon.com/images/I/613uNPTC49L._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B09GYSKD6B?&linkCode=ll2&tag=dopmi0b-20&linkId=1cc4183eb9add9704e40a4a7acf670ae&ref_=as_li_ss_tl',
  ),
  'purina-one-cat-0-2000': StoreReviewAmazonListing(
    'B096MZM61J',
    'https://m.media-amazon.com/images/I/71rsY+ImBLL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B096MZM61J?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=e9c52dccfade7f393c6accf74044c567&ref_=as_li_ss_tl',
  ),
  'purina-one-dog-small-0-3500': StoreReviewAmazonListing(
    'B096N1C82L',
    'https://m.media-amazon.com/images/I/7197MsN9ePL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B096N1C82L?&linkCode=ll2&tag=dopmi0b-20&linkId=25ced20764f13263dc449d2a3330a683&ref_=as_li_ss_tl',
  ),
  'royal-canin-kitten-0-1370': StoreReviewAmazonListing(
    'B0BX1HC83G',
    'https://m.media-amazon.com/images/I/71JX3QRQO8L._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0BX1HC83G?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=f00f8edbde747c76d5bde229049f5f7b&ref_=as_li_ss_tl',
  ),
  'whiskas-adult-1-20000': StoreReviewAmazonListing(
    'B0CK38FM2J',
    'https://m.media-amazon.com/images/I/71zz5nCxX-L._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0CK38FM2J?&linkCode=ll2&tag=dopmi0b-20&linkId=56582d89f7387fd4a209b3da12d138df&ref_=as_li_ss_tl',
  ),
  'whiskas-adult-1-3000': StoreReviewAmazonListing(
    'B01N0269PK',
    'https://m.media-amazon.com/images/I/71vyPPvQmPL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B01N0269PK?th=1&linkCode=ll2&tag=dopmi0b-20&linkId=c5248d09e39998991681cb96f2aaba41&ref_=as_li_ss_tl',
  ),
  'whiskas-adult-1-4500': StoreReviewAmazonListing(
    'B0DZ9RBNMT',
    'https://m.media-amazon.com/images/I/71A0veeq8rL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0DZ9RBNMT?&linkCode=ll2&tag=dopmi0b-20&linkId=82dc3154564b6fdd0aac05faa93e4056&ref_=as_li_ss_tl',
  ),
  'whiskas-adult-1-9000': StoreReviewAmazonListing(
    'B07CMKYWRN',
    'https://m.media-amazon.com/images/I/71f-JqHhdOL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B07CMKYWRN?&linkCode=ll2&tag=dopmi0b-20&linkId=cfb3e66e162d6b0e59606fb87ed4f733&ref_=as_li_ss_tl',
  ),
  'whiskas-adult-2-3000': StoreReviewAmazonListing(
    'B0DZB3J5RN',
    'https://m.media-amazon.com/images/I/71tzENtpwaL._AC_SL1500_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0DZB3J5RN?&linkCode=ll2&tag=dopmi0b-20&linkId=6688483751ec6c68523929ff4383eed6&ref_=as_li_ss_tl',
  ),
  'whiskas-kitten-1-1400': StoreReviewAmazonListing(
    'B0G73RPDG7',
    'https://m.media-amazon.com/images/I/61RABkITeJL._AC_SY300_SX300_QL70_ML2_.jpg',
    productUrl: 'https://www.amazon.com.mx/dp/B0G73RPDG7?&linkCode=ll2&tag=dopmi0b-20&linkId=ef86b4ec271aabe9367607782bc44561&ref_=as_li_ss_tl',
  ),
};
