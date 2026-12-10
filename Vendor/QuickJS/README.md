# QuickJS core

This directory contains unmodified core files from upstream QuickJS
`quickjs-2026-06-04.tar.xz`, SHA-256
`b376e839b322978313d929fd20663b11ba58b75df5a46c126dd19ea2fa70ad2a`.
The archive is available at
<https://bellard.org/quickjs/quickjs-2026-06-04.tar.xz>. The hash identifies
the retrieved bytes; it is not an independent signature.

QuickJS is distributed under the MIT license in `LICENSE`. The generated
Unicode tables use Unicode data; `LICENSE-UNICODE.txt` retains the Unicode
license notice as a precaution. This is not a complete legal or security audit.
The optional `quickjs-libc` library, its OS and filesystem modules, the CLI,
and module loaders are not included.

Check the selected upstream files against the original archive with:

```sh
sh Tools/vendor-quickjs.sh --check /path/to/quickjs-2026-06-04.tar.xz
```

The associated runtime is restricted to synthetic research. The interpreter
is native code in the host process, not an operating-system security boundary.
Do not enable it for real financial data, production Automation scripts, or
network access based on these files. See
`docs/research/code-mode-ios-runtime-policy-20261209.md`.
