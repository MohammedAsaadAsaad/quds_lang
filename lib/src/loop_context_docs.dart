/// English editor documentation for the user-approved loop context receiver.
const loopContextDocs = <String, String>{
  'index':
      'Zero-based index of the nearest enclosing loop body. The first entry is 0. '
          'A nested loop header reads its enclosing loop context.\n\n'
          '```quds\nfor item in [10, 20]:\n  print \$.index\n```',
  'iteration': 'One-based iteration number of the nearest enclosing loop body. '
      'The first entry is 1; entries that continue still count.\n\n'
      '```quds\nrepeat 3:\n  print \$.iteration\n```',
  'item': 'The current for-in binding, with its original static type. '
      'Available in for-in, await-for and collection-for bodies. '
      'It is unavailable in while, C-style for and repeat.\n\n'
      '```quds\nfor item in [10, 20]:\n  print \$.item\n```',
  'isFirst': 'True only on the first entry of the nearest enclosing loop body. '
      'Reading it does not prefetch an item or inspect the collection length.\n\n'
      '```quds\nfor item in [10, 20]:\n  print \$.isFirst\n```',
  'isLast': 'True only on the last entry of a bounded enclosing loop body '
      '(for-in, repeat count, comprehension, or retry).\n\n'
      '```quds\nfor item in [10, 20]:\n  print \$.isLast\n```',
  'prev': 'The previous item in the enclosing for-in or comprehension loop, '
      'or null on the first iteration. Static type is T?.\n\n'
      '```quds\nfor item in [10, 20, 30]:\n  print \$.prev\n```',
  'next': 'The next item in the enclosing for-in or comprehension loop, '
      'or null on the last iteration. Static type is T?.\n\n'
      '```quds\nfor item in [10, 20, 30]:\n  print \$.next\n```',
};
