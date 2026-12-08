import 'package:quds/quds.dart';
import 'package:quds/src/dart_migrator.dart';
import 'package:quds/src/editor_engine/dart_to_quds_converter.dart';
import 'package:test/test.dart';

void main() {
  group(
      'Package 4 — Upgraded Dart -> Quds 1.4 migrator & web snippet converter',
      () {
    test(
        'convertDartToQuds collapses boilerplate Dart data class into @Json value class with line stats',
        () {
      const dartCode = '''
class User {
  final String name;
  final int age;

  const User({required this.name, required this.age});

  User copyWith({String? name, int? age}) =>
      User(name: name ?? this.name, age: age ?? this.age);

  Map<String, dynamic> toJson() => {'name': name, 'age': age};

  factory User.fromJson(Map<String, dynamic> json) =>
      User(name: json['name'] as String, age: json['age'] as int);

  @override
  bool operator ==(Object other) =>
      other is User && other.name == name && other.age == age;

  @override
  int get hashCode => Object.hash(name, age);
}

String describe(User u) => '\${u.name}:\${u.age}';
''';
      final result = convertDartToQuds(dartCode, verifySemantics: true);
      expect(result.issues, isEmpty);
      expect(result.qudsSource, isNotNull);
      expect(result.qudsSource, contains('@Json'));
      expect(result.qudsSource, contains('value class User:'));
      expect(result.qudsSource, isNot(contains('copyWith')));
      expect(result.qudsSource, isNot(contains('hashCode')));
      expect(result.savedPercent, greaterThanOrEqualTo(50));
      expect(result.notes.join('\n'), contains('@Json value class'));
    });

    test(
        'convertDartSnippetToQuds (web-safe) converts data class, setState lambda, and tryParse cleanly',
        () {
      const dartSnippet = '''
class Product {
  final String title;
  final double price;
  const Product({required this.title, required this.price});

  Product copyWith({String? title, double? price}) =>
      Product(title: title ?? this.title, price: price ?? this.price);

  Map<String, dynamic> toJson() => {'title': title, 'price': price};

  factory Product.fromJson(Map<String, dynamic> json) =>
      Product(title: json['title'], price: json['price']);

  @override
  bool operator ==(Object other) =>
      other is Product && other.title == title && other.price == price;

  @override
  int get hashCode => Object.hash(title, price);
}

void onSave() {
  final parsed = int.tryParse('42');
  setState(() {
    saving = true;
    status = 'Saved';
  });
}
''';
      final converted = convertDartSnippetToQuds(dartSnippet);
      expect(converted.qudsCode, contains('@Json'));
      expect(converted.qudsCode, contains('value class Product:'));
      expect(converted.qudsCode, contains('setState(() -> :'));
      expect(converted.qudsCode, contains('("42" to? int)'));
      expect(converted.savedPercent, greaterThanOrEqualTo(40));
      // Output parses cleanly as valid Quds 1.4!
      expect(
        () => Parser(Lexer().tokenize(converted.qudsCode)).parse(),
        returnsNormally,
      );
    });
  });
}
