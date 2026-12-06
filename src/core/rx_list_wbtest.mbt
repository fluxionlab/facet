///|
/// Reference O(n^2) DP computing the exact optimal length of the longest
/// strictly increasing subsequence of `seq`, used to verify O(n log n) LIS.
fn reference_lis_length(seq : Array[Int32]) -> Int32 {
  let n = seq.length()
  if n == 0 {
    return 0
  }
  let dp : Array[Int32] = Array::make(n, 1)
  let mut best = 1
  for i = 0; i < n; i = i + 1 {
    for j = 0; j < i; j = j + 1 {
      if seq[j] < seq[i] && dp[j] + 1 > dp[i] {
        dp[i] = dp[j] + 1
      }
    }
    if dp[i] > best {
      best = dp[i]
    }
  }
  best
}

///|
fn assert_valid_optimal_lis(seq : Array[Int32]) -> Unit raise {
  let idxs = longest_increasing_subsequence_indices(seq)
  let expected_len = reference_lis_length(seq)
  assert_eq(idxs.length(), expected_len)
  let n = seq.length()
  for k = 0; k < idxs.length(); k = k + 1 {
    let idx = idxs[k]
    assert_true(idx >= 0 && idx < n)
    if k > 0 {
      assert_true(idxs[k - 1] < idx)
      assert_true(seq[idxs[k - 1]] < seq[idx])
    }
  }
}

///|
fn check_all_permutations(
  arr : Array[Int32],
  start : Int32,
  checked_count : Array[Int32],
) -> Unit raise {
  let n = arr.length()
  if start == n {
    assert_valid_optimal_lis(arr)
    checked_count[0] = checked_count[0] + 1
    return
  }
  for i = start; i < n; i = i + 1 {
    let tmp = arr[start]
    arr[start] = arr[i]
    arr[i] = tmp
    check_all_permutations(arr, start + 1, checked_count)
    arr[i] = arr[start]
    arr[start] = tmp
  }
}

///|
test "LIS boundary cases: empty, single, sorted, reversed, duplicates, negatives" {
  assert_eq(longest_increasing_subsequence_indices([]), [])
  assert_eq(longest_increasing_subsequence_indices([0]), [0])
  assert_eq(longest_increasing_subsequence_indices([0, 1, 2, 3, 4]), [
    0, 1, 2, 3, 4,
  ])
  // Strictly descending: LIS length must be 1.
  let desc = longest_increasing_subsequence_indices([4, 3, 2, 1, 0])
  assert_eq(desc.length(), 1)
  assert_valid_optimal_lis([4, 3, 2, 1, 0])
  // Swap(0, 4) on [0,1,2,3,4] -> [4,1,2,3,0]: middle [1,2,3] must stay fixed (indices 1,2,3).
  assert_eq(longest_increasing_subsequence_indices([4, 1, 2, 3, 0]), [1, 2, 3])
  // Reposition(4 -> 1) -> [0,4,1,2,3]: LIS is [0,1,2,3] at indices [0,2,3,4].
  assert_eq(longest_increasing_subsequence_indices([0, 4, 1, 2, 3]), [
    0, 2, 3, 4,
  ])
  // Duplicates must enforce strict increase (<).
  assert_valid_optimal_lis([2, 2, 2, 2])
  assert_eq(longest_increasing_subsequence_indices([2, 2, 2, 2]).length(), 1)
  assert_valid_optimal_lis([3, 1, 2, 2, 3, 3, 4])
  // Negatives and classic LIS vector.
  assert_valid_optimal_lis([-5, -1, -3, 0, -2, 4])
  assert_valid_optimal_lis([10, 9, 2, 5, 3, 7, 101, 18])
}

///|
test "LIS is strictly valid and optimal across all 120 permutations of length 5" {
  let count4 : Array[Int32] = [0]
  check_all_permutations([0, 1, 2, 3], 0, count4)
  assert_eq(count4[0], 24)

  let count5 : Array[Int32] = [0]
  check_all_permutations([0, 1, 2, 3, 4], 0, count5)
  assert_eq(count5[0], 120)
}
