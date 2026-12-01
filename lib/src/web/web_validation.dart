/// Pure-Dart structured schema validation and RFC 7807 `ProblemDetails`
/// (`application/problem+json`) response builder for Quds Web.
library;

/// RFC 7807 standardized HTTP error payload (`application/problem+json`).
class QudsProblemDetails {
  const QudsProblemDetails({
    required this.status,
    required this.title,
    this.type = 'about:blank',
    this.detail,
    this.instance,
    this.errors = const {},
  });

  final int status;
  final String title;
  final String type;
  final String? detail;
  final String? instance;
  final Map<String, List<String>> errors;

  Map<String, Object?> toJson() => {
        'type': type,
        'title': title,
        'status': status,
        if (detail != null && detail!.isNotEmpty) 'detail': detail,
        if (instance != null && instance!.isNotEmpty) 'instance': instance,
        if (errors.isNotEmpty) 'errors': errors,
      };
}

/// Result of validating an input map against a declarative schema map.
class QudsValidationResult {
  const QudsValidationResult({
    required this.isValid,
    required this.data,
    required this.errors,
  });

  final bool isValid;
  final Map<String, Object?> data;
  final Map<String, List<String>> errors;

  QudsProblemDetails toProblemDetails({String? instance}) => QudsProblemDetails(
        status: 422,
        type: 'https://quds-lang.dev/problems/validation-error',
        title: 'One or more validation errors occurred.',
        detail: 'Request payload failed schema validation.',
        instance: instance,
        errors: errors,
      );
}

/// Validates request data maps against declarative field rules:
/// ```quds
/// schema = {
///   "email": {"type": "string", "required": true, "email": true},
///   "age":   {"type": "int", "min": 18, "max": 120},
///   "role":  {"type": "string", "oneOf": ["user", "admin"], "default": "user"},
/// }
/// ```
class QudsSchemaValidator {
  const QudsSchemaValidator._();

  static final RegExp _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static QudsValidationResult validate(
    Map<String, Object?> input,
    Map<String, Object?> schema,
  ) {
    final cleaned = <String, Object?>{};
    final errors = <String, List<String>>{};

    void addError(String field, String msg) {
      errors.putIfAbsent(field, () => []).add(msg);
    }

    for (final entry in schema.entries) {
      final field = entry.key;
      final rawRule = entry.value;
      final rule = rawRule is Map
          ? rawRule.map((k, v) => MapEntry('$k', v))
          : <String, Object?>{'type': '$rawRule'};

      final required = rule['required'] == true;
      final hasDefault = rule.containsKey('default');
      var value = input[field];

      if (value == null || (value is String && value.trim().isEmpty)) {
        if (hasDefault) {
          cleaned[field] = rule['default'];
          continue;
        }
        if (required) {
          addError(field, 'Field "$field" is required.');
        }
        continue;
      }

      final expectedType = '${rule['type'] ?? 'any'}'.toLowerCase();
      final coerced = _coerceType(value, expectedType);
      if (coerced == null && expectedType != 'any') {
        addError(field, 'Field "$field" must be of type $expectedType.');
        continue;
      }
      value = coerced ?? value;

      if (value is String) {
        final minLen = (rule['minLength'] as num?)?.toInt();
        final maxLen = (rule['maxLength'] as num?)?.toInt();
        if (minLen != null && value.length < minLen) {
          addError(field, 'Minimum length is $minLen characters.');
        }
        if (maxLen != null && value.length > maxLen) {
          addError(field, 'Maximum length is $maxLen characters.');
        }
        if (rule['email'] == true && !_emailRe.hasMatch(value.trim())) {
          addError(field, 'Must be a valid email address.');
        }
        final pattern = rule['pattern']?.toString();
        if (pattern != null &&
            pattern.isNotEmpty &&
            !RegExp(pattern).hasMatch(value)) {
          addError(field, 'Value does not match required pattern.');
        }
      }

      if (value is num) {
        final min = rule['min'] as num?;
        final max = rule['max'] as num?;
        if (min != null && value < min) {
          addError(field, 'Minimum allowed value is $min.');
        }
        if (max != null && value > max) {
          addError(field, 'Maximum allowed value is $max.');
        }
      }

      if (value is List) {
        final minItems = (rule['minItems'] as num?)?.toInt();
        final maxItems = (rule['maxItems'] as num?)?.toInt();
        if (minItems != null && value.length < minItems) {
          addError(field, 'Must contain at least $minItems items.');
        }
        if (maxItems != null && value.length > maxItems) {
          addError(field, 'Must contain at most $maxItems items.');
        }
      }

      final oneOf = rule['oneOf'];
      if (oneOf is List && !oneOf.contains(value)) {
        addError(field, 'Must be one of: ${oneOf.join(', ')}.');
      }

      // Nested object schema support.
      final nestedProps = rule['properties'];
      if (value is Map && nestedProps is Map) {
        final nestedRes = validate(
          value.map((k, v) => MapEntry('$k', v)),
          nestedProps.map((k, v) => MapEntry('$k', v)),
        );
        if (!nestedRes.isValid) {
          nestedRes.errors.forEach((k, v) {
            for (final msg in v) {
              addError('$field.$k', msg);
            }
          });
          continue;
        }
        value = nestedRes.data;
      }

      cleaned[field] = value;
    }

    return QudsValidationResult(
      isValid: errors.isEmpty,
      data: cleaned,
      errors: errors,
    );
  }

  static Object? _coerceType(Object value, String type) {
    switch (type) {
      case 'any':
        return value;
      case 'string':
      case 'str':
        return value is String ? value : '$value';
      case 'int':
      case 'integer':
        if (value is int) return value;
        if (value is num && value == value.toInt()) return value.toInt();
        if (value is String) return int.tryParse(value.trim());
        return null;
      case 'num':
      case 'number':
      case 'double':
      case 'float':
        if (value is num) return value.toDouble();
        if (value is String) return double.tryParse(value.trim());
        return null;
      case 'bool':
      case 'boolean':
        if (value is bool) return value;
        if (value is String) {
          final lower = value.trim().toLowerCase();
          if (lower == 'true' || lower == '1' || lower == 'yes') return true;
          if (lower == 'false' || lower == '0' || lower == 'no') return false;
        }
        return null;
      case 'list':
      case 'array':
        return value is List ? value : null;
      case 'map':
      case 'object':
        return value is Map ? value : null;
      default:
        return value;
    }
  }
}
