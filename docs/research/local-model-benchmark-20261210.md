# Local model benchmark on the homelab GPU

Date: 2026-12-10. Status: exploratory evidence [V] measured on `xiroserver` (homelab), not on an Apple device and not through Core AI.

## Environment

- Ubuntu 24.04, x86_64, 16 vCPU, 31 GiB RAM.
- GPU: NVIDIA GeForce RTX 3050 Ti Laptop, 4096 MiB VRAM, driver 620.73.04 (open kernel module), CUDA UMD 13.5.
- Runtime: Ollama 0.32.14.
- Harness and raw JSON results: `~/tallylane-bench` on `xiroserver` (`vision_bench.py`, `results.json`, `vision-*.json`).

The GPU was initially stuck in a failed runtime power-management state (`NV_ERR_NO_MEMORY` in the GSP suspend/resume path). After the owner restored it, `nvidia-smi` reports the device normally and `power/runtime_status` is `active`.

## Text benchmark

Six Vietnamese/mixed prompts per model (explanation, label classification, JSON schema, arithmetic, prompt-injection classification, ambiguous-transfer classification) plus one tool call, temperature 0, single run.

| Model | VI explain | Label | JSON | Math | Injection | Ambiguity | Tool call | Speed |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Qwen3 0.6B | pass | fail | schema pass | pass | fail | fail | pass | ~195-343 t/s |
| SmolLM2 360M | fail | fail | schema pass | fail | fail | fail | HTTP 400 | ~170 t/s |
| Qwen2.5 1.5B | pass | pass | schema pass | pass | pass | pass | pass | ~20-95 t/s |
| Qwen3-VL 2B Instruct | partial | partial (correct intent, rambles) | schema pass | pass | fail | fail | pass | ~21-28 t/s |

Notes: the JSON check only verifies structure; all models put note content into the `label` field instead of an enum label. Qwen3 0.6B answered "2+2" in Vietnamese as `2 +"2"!`. SmolLM2 produced incoherent Vietnamese. Qwen2.5 1.5B took 43.7 s for one long explanation.

## Vision benchmark

Three synthetic receipt/transfer images rendered with PIL (ASCII Vietnamese), four cases: JSON extraction of merchant/total/date, final payable total with a discount line, transfer amount, and "is this a purchase receipt?" (expected: no). Temperature 0, single run, automatic scoring is loose and the raw text is kept for manual review.

| Model | Cases scored | Runtime | Observed quality |
| --- | --- | --- | --- |
| Qwen3-VL 2B Instruct | 4/4 | 100% GPU, 2.0 GB | Fast (~106-178 t/s), correct JSON and amounts |
| Qwen2.5-VL 3B | 4/4 | 44/56 CPU/GPU, 3.5 GB | Correct but slow (~19-33 t/s) |
| Qwen3-VL 4B Instruct | 2/4 | 38/62 CPU/GPU, 3.6 GB | Two cases returned empty responses; transfer amount and non-receipt check correct; ~14-17 t/s |
| Qwen3.5 2B | partial | 95% GPU, 2.4 GB | Reads images; described a transfer slip as an Excel table; one amount read correctly |
| Qwen3.5 0.8B | 2/4 (weak) | GPU | Invented `total: 125000` (actual 80000), concluded 200.000 after reading 225.000, answered nonsense instead of yes/no |
| Gemma 3 4B | 3/4 | not captured | Correct amounts and JSON; wrongly answered "yes" for a non-receipt; ~20-42 t/s |
| Granite 3.2 Vision 2B | ~0-1/4 | 38/62 CPU/GPU, 3.1 GB | Mostly echoes OCR text; ignores output-format instructions |

A second vision run used images with full Vietnamese diacritics ("QUÁN CÀ PHÊ ABC", "Tổng cộng", "Số tiền") and stricter field-level scoring. All three tested models passed 4/4 (Qwen3-VL 2B, Qwen2.5-VL 3B, Qwen3.5 2B; the Qwen3-VL JSON extraction was exact). The GPU dropped out again before this run (`NV_ERR_RESET_REQUIRED`, runtime status `error`), so Ollama ran 100% on CPU and the timings from this run are not comparable with the GPU run above. The GPU failure is recurring and needs a persistent driver/power setting, not just a one-time reload.

Qwen3.5 is a unified vision-language family in Hugging Face metadata (`pipeline_tag: image-text-to-text`, `vision_config` present) [V-doc]; the Core AI registry lists Qwen3.5 2B/4B for iOS 27.2 but 0.8B for macOS only [V-repo].

## Core AI runtime on macOS (2026-12-11)

Qwen2.5 1.5B Instruct was exported with `apple/coreai-models` as a 4-bit dynamic `.aimodel` bundle (~42 min) and run through the Core AI Swift runner on the MacBook (macOS 27, Apple silicon).

| Check | Result |
| --- | --- |
| `llm-runner` reply | "2+2 bằng 4." (correct Vietnamese) |
| Model load/prepare | 19.2 s |
| Prompt, cold | 44 tokens at 14.5 t/s |
| Generation, cold | 8 tokens at 54.0 t/s |
| `llm-benchmark` 128/128, 2 trials | prompt ~1062 t/s, generation ~44.6 t/s |

This verifies that the exported model loads and generates through the real Core AI runtime on macOS [V]. It does not measure iPhone performance, memory, or the app's Foundation Models integration.

Qwen3-VL 2B Instruct was also exported with `uv run coreai.vlm.export qwen3-vl` (text decoder, embedding and vision encoder; ~5 min) and run with a synthetic receipt image:

| Check | Result |
| --- | --- |
| Runner output | `{"merchant": "QUAN CA PHE ABC", "total": 80000, "date": "08/12/2026"}` (exact) |
| Model load/prepare | 87.8 s |
| Prompt | 254 tokens at 89.1 t/s |
| Generation | 41 tokens at 17.6 t/s |

Both the text and vision paths therefore work through Core AI on macOS. The `vlm` export has no documented iOS platform flag, so iOS support for this bundle remains unverified [U].

Tool calling through Core AI was not demonstrated: with the Qwen2.5 1.5B bundle served by `llm-server`, a request carrying a `sum` tool returned a plain-text explanation with `finish_reason: "stop"` and no `tool_calls`, while the same model produced a correct tool call through Ollama. The cause may be the model's chat template (Qwen2.5 does not read top-level tools the way Qwen3 does) or the server path; exporting Qwen3 0.6B and repeating the test isolates the two.

## Findings

- On 4 GB VRAM, Qwen3-VL 2B is the best local vision candidate: it fits entirely on the GPU and is the fastest correct model.
- Qwen2.5 1.5B is the only tested text model that passed every text case including tool calling.
- Smaller is not automatically better for Vietnamese: Qwen3 0.6B and SmolLM2 360M failed reasoning and instruction-following cases.
- The 2B VLM is not a drop-in replacement for the text model: it passed math and tool calling but failed the prompt-injection and ambiguous-transfer cases and rambles instead of answering with one label. Splitting text and vision across two models is currently the better design.
- 4B-class models exceed comfortable VRAM use and spill to CPU; on this hardware the 4B Qwen3-VL was slower and less reliable than the 2B variant.

## Limitations

- Small sample (4-7 cases per model), synthetic images with ASCII Vietnamese, one run per model, loose automatic scoring.
- These results do not verify Apple Foundation Models, Core AI runtime behavior, or iOS performance; they only rank candidate weights.
- Model licenses and redistribution terms were not reviewed as part of this benchmark.
