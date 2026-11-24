# File-disappearance probe

This probe enumerates one file with `Directory.readFrom`, deletes it, then calls
methods on the stale `FileInfo` value.

Verified environment: Cangjie 1.0.5, Windows x64.

Observed result: `isRegular()` or `size` after removal raises `FSException` with
the message `Native function error.`. The production scanner therefore catches
filesystem failures around each enumerated child rather than relying on an
earlier `exists()` check.

Build with:

```powershell
cjpm build -o cjdu-toctou-probe
```

The product-level regression is
`recordsEntryThatDisappearsAfterEnumeration` in `src/cli_test.cj`.
