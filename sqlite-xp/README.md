# sqlite3.dll for Windows XP ... 11 (32-bit)

The official sqlite3.dll from sqlite.org no longer starts on Windows XP:
recent SQLite versions call `GetTickCount64` and slim reader/writer locks,
which exist only since Windows Vista.

The `sqlite3.dll` next to the project is built from the original SQLite
amalgamation (version 3.54.1, public domain) with three small replacements,
see `xpsqlite.c`:

- `GetTickCount64` -> `GetTickCount` (used only as a bit of randomness);
- slim reader/writer locks -> a small lock on an interlocked flag.

`xprt.c` holds the 64-bit division helpers and the DLL entry point.
The DLL uses only kernel32.dll and msvcrt.dll functions that exist on
Windows XP SP2/SP3, so the same file works on XP, 7, 10 and 11.

How it was built (Linux, clang 18, mingw-w64 headers, no mingw runtime):

    clang --target=i686-w64-mingw32 -nostdlibinc -isystem <mingw-w64-headers> \
      -O2 -march=i686 -D_WIN32_WINNT=0x0501 -DWINVER=0x0501 \
      "-DSQLITE_API=__declspec(dllexport)" -DSQLITE_WIN32_MALLOC \
      -DSQLITE_THREADSAFE=1 -DSQLITE_ENABLE_FTS5 -DSQLITE_ENABLE_RTREE -DSQLITE_DQS=0 \
      -c xpsqlite.c -o xpsqlite.o
    clang (same flags) -c xprt.c -o xprt.o
    llvm-dlltool -m i386 -k -d kernel32.def -l libkernel32.a
    llvm-dlltool -m i386 -d msvcrt.def -l libmsvcrt.a
    ld.lld -m i386pe --shared -e _DllMainCRTStartup@12 --enable-stdcall-fixup \
      --major-os-version 5 --minor-os-version 1 \
      --major-subsystem-version 5 --minor-subsystem-version 1 \
      -o sqlite3.dll xpsqlite.o xprt.o libkernel32.a libmsvcrt.a
