import 'package:dopmi_mobile/features/adoption/adoption_traits.dart';
import 'package:dopmi_mobile/features/adoption/community_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('adoption size agrees with sex without changing the stored key', () {
    for (final (size, female, male) in [
      ('small', 'Chica', 'Chico'),
      ('medium', 'Mediana', 'Mediano'),
      ('large', 'Grande', 'Grande'),
    ]) {
      final pet = Adoption({'sex': 'female', 'size': size});
      expect(pet.displaySize, female);
      expect(pet.text('size'), size);
      expect(Adoption({'sex': 'male', 'size': size}).displaySize, male);
    }
    expect(Adoption({'sex': 'female'}).displaySize, isNull);
  });

  test('female labels include legacy traits and preserve invariant words', () {
    final pet = Adoption({'sex': 'female'});
    const expected = {
      'alegre': 'Alegre',
      'playful': 'Juguetona',
      'tranquilo': 'Tranquila',
      'nervioso': 'Nerviosa',
      'dormilon': 'Dormilona',
      'protector': 'Protectora',
      'obediente': 'Obediente',
      'affectionate': 'Cariñosa',
      'timido': 'Tímida',
      'calm': 'Tranquila',
      'active': 'Activa',
      'sociable': 'Sociable',
      'independent': 'Independiente',
      'feliz': 'Feliz',
      'esperanzado': 'Esperanzada',
      'emocionado': 'Emocionada',
      'triste': 'Triste',
      'enojado': 'Enojada',
      'ansioso': 'Ansiosa',
      'contento': 'Contenta',
      'satisfecho': 'Satisfecha',
      'solo': 'Sola',
    };
    final male = Adoption({'sex': 'male'});
    final labels = {...personalityLabels, ...legacyPersonalityLabels};
    expect(expected.keys, unorderedEquals(labels.keys));
    for (final entry in labels.entries) {
      expect(
        pet.displayPersonality(entry.key),
        expected[entry.key],
        reason: entry.key,
      );
      expect(male.displayPersonality(entry.key), entry.value);
    }
    expect(pet.displayPersonality('otro'), 'otro');
    expect(pet.personality, isEmpty);
  });
}
