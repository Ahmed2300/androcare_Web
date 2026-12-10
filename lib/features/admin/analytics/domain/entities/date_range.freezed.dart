// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'date_range.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AnalyticsDateRange {
  /// Period start (inclusive, UTC)
  DateTime get start;

  /// Period end (inclusive, UTC, >= start)
  DateTime get end;

  /// Create a copy of AnalyticsDateRange
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AnalyticsDateRangeCopyWith<AnalyticsDateRange> get copyWith =>
      _$AnalyticsDateRangeCopyWithImpl<AnalyticsDateRange>(
          this as AnalyticsDateRange, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AnalyticsDateRange &&
            (identical(other.start, start) || other.start == start) &&
            (identical(other.end, end) || other.end == end));
  }

  @override
  int get hashCode => Object.hash(runtimeType, start, end);

  @override
  String toString() {
    return 'AnalyticsDateRange(start: $start, end: $end)';
  }
}

/// @nodoc
abstract mixin class $AnalyticsDateRangeCopyWith<$Res> {
  factory $AnalyticsDateRangeCopyWith(
          AnalyticsDateRange value, $Res Function(AnalyticsDateRange) _then) =
      _$AnalyticsDateRangeCopyWithImpl;
  @useResult
  $Res call({DateTime start, DateTime end});
}

/// @nodoc
class _$AnalyticsDateRangeCopyWithImpl<$Res>
    implements $AnalyticsDateRangeCopyWith<$Res> {
  _$AnalyticsDateRangeCopyWithImpl(this._self, this._then);

  final AnalyticsDateRange _self;
  final $Res Function(AnalyticsDateRange) _then;

  /// Create a copy of AnalyticsDateRange
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? start = null,
    Object? end = null,
  }) {
    return _then(_self.copyWith(
      start: null == start
          ? _self.start
          : start // ignore: cast_nullable_to_non_nullable
              as DateTime,
      end: null == end
          ? _self.end
          : end // ignore: cast_nullable_to_non_nullable
              as DateTime,
    ));
  }
}

/// Adds pattern-matching-related methods to [AnalyticsDateRange].
extension AnalyticsDateRangePatterns on AnalyticsDateRange {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_AnalyticsDateRange value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AnalyticsDateRange() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(
    TResult Function(_AnalyticsDateRange value) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AnalyticsDateRange():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(
    TResult? Function(_AnalyticsDateRange value)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AnalyticsDateRange() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(DateTime start, DateTime end)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AnalyticsDateRange() when $default != null:
        return $default(_that.start, _that.end);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(DateTime start, DateTime end) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AnalyticsDateRange():
        return $default(_that.start, _that.end);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(DateTime start, DateTime end)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AnalyticsDateRange() when $default != null:
        return $default(_that.start, _that.end);
      case _:
        return null;
    }
  }
}

/// @nodoc

class _AnalyticsDateRange implements AnalyticsDateRange {
  const _AnalyticsDateRange({required this.start, required this.end});

  /// Period start (inclusive, UTC)
  @override
  final DateTime start;

  /// Period end (inclusive, UTC, >= start)
  @override
  final DateTime end;

  /// Create a copy of AnalyticsDateRange
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AnalyticsDateRangeCopyWith<_AnalyticsDateRange> get copyWith =>
      __$AnalyticsDateRangeCopyWithImpl<_AnalyticsDateRange>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AnalyticsDateRange &&
            (identical(other.start, start) || other.start == start) &&
            (identical(other.end, end) || other.end == end));
  }

  @override
  int get hashCode => Object.hash(runtimeType, start, end);

  @override
  String toString() {
    return 'AnalyticsDateRange(start: $start, end: $end)';
  }
}

/// @nodoc
abstract mixin class _$AnalyticsDateRangeCopyWith<$Res>
    implements $AnalyticsDateRangeCopyWith<$Res> {
  factory _$AnalyticsDateRangeCopyWith(
          _AnalyticsDateRange value, $Res Function(_AnalyticsDateRange) _then) =
      __$AnalyticsDateRangeCopyWithImpl;
  @override
  @useResult
  $Res call({DateTime start, DateTime end});
}

/// @nodoc
class __$AnalyticsDateRangeCopyWithImpl<$Res>
    implements _$AnalyticsDateRangeCopyWith<$Res> {
  __$AnalyticsDateRangeCopyWithImpl(this._self, this._then);

  final _AnalyticsDateRange _self;
  final $Res Function(_AnalyticsDateRange) _then;

  /// Create a copy of AnalyticsDateRange
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? start = null,
    Object? end = null,
  }) {
    return _then(_AnalyticsDateRange(
      start: null == start
          ? _self.start
          : start // ignore: cast_nullable_to_non_nullable
              as DateTime,
      end: null == end
          ? _self.end
          : end // ignore: cast_nullable_to_non_nullable
              as DateTime,
    ));
  }
}

// dart format on
