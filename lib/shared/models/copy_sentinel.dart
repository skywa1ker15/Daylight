/// Sentinel used by `copyWith` methods so nullable fields can be explicitly
/// cleared: `habit.copyWith(description: null)` clears, omitting keeps.
const Object unset = _Unset();

class _Unset {
  const _Unset();
}

/// Resolves a `copyWith` argument against the current value.
T pick<T>(Object? argument, T current) => identical(argument, unset) ? current : argument as T;
