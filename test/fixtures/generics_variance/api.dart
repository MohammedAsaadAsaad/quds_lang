// Foreign Dart fixture for QUDS-024 / QUDS-040 / QUDS-099 / QUDS-100
// recursive F-bounded generics, raw generic bounds, and Comparable interop.

abstract class NativeRecursiveNode<T extends NativeRecursiveNode<T>> {
  final int weight;
  const NativeRecursiveNode(this.weight);
  T stronger(T other);
}

class NativeWeightedNode extends NativeRecursiveNode<NativeWeightedNode> {
  final String tag;
  const NativeWeightedNode(this.tag, super.weight);

  @override
  NativeWeightedNode stronger(NativeWeightedNode other) =>
      weight >= other.weight ? this : other;
}

T pickComparableMax<T extends Comparable<T>>(T a, T b) =>
    a.compareTo(b) >= 0 ? a : b;

T pickStrongerNode<T extends NativeRecursiveNode<T>>(T a, T b) => a.stronger(b);

class NativeBoundedBox<T extends num> {
  final T value;
  const NativeBoundedBox(this.value);
  double doubled() => value.toDouble() * 2.0;
}
