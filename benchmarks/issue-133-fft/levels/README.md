# 修正前後の帯域レベルの比較

アプリと Wiki の各リポジトリを取得する。アプリのリポジトリのルートで次を実行し、1行目には Wiki 内のこのディレクトリの絶対パスを指定する。

```sh
levels_dir=/path/to/simple-media-player.wiki/benchmarks/issue-133-fft/levels
comparison_dir="$(mktemp -d)"
fft_path=SimpleMediaPlayer/Services/SpectrumFFT.swift
git show "db5f58e:$fft_path" | sed 's/final class SpectrumFFT/final class ReferenceFFT/' > "$comparison_dir/ReferenceFFT.swift"
git show "5847961:$fft_path" > "$comparison_dir/SpectrumFFT.swift"
xcrun swiftc -O "$comparison_dir/ReferenceFFT.swift" "$comparison_dir/SpectrumFFT.swift" "$levels_dir/main.swift" -o "$comparison_dir/levels"
"$comparison_dir/levels"
```

窓長を伸縮させながら、同じ入力を両方の実装に順に渡す。入力長は512〜131,072サンプルで、800、1,600、4,800のように2の累乗にならない場合も含める。macOS 27.0.1（arm64）、Swift 6.4.2 で比較した6,720個の帯域レベルのうち、178個でビット表現が異なった。最大絶対差は 1.7881393 × 10⁻⁷ だった。
