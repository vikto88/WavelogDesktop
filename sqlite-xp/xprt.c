/* What the C compiler needs and msvcrt.dll does not have under these names:
   64-bit division for 32-bit x86 (normally libgcc), the DLL entry point,
   and _localtime32 (XP's msvcrt calls it "localtime"). */
#include <windows.h>
#include <time.h>

typedef unsigned long long u64;
typedef long long s64;

static u64 udivmod(u64 n, u64 d, u64 *rem)
{
  u64 q = 0, r = 0;
  int i;
  if (d == 0) { if (rem) *rem = 0; return 0; }
  if ((n >> 32) == 0 && (d >> 32) == 0) {   /* fast path: 32-bit numbers */
    unsigned a = (unsigned)n, b = (unsigned)d;
    if (rem) *rem = a % b;
    return a / b;
  }
  for (i = 63; i >= 0; i--) {
    r = (r << 1) | ((n >> i) & 1);
    if (r >= d) { r -= d; q |= (u64)1 << i; }
  }
  if (rem) *rem = r;
  return q;
}

u64 __udivdi3(u64 a, u64 b) { return udivmod(a, b, 0); }
u64 __umoddi3(u64 a, u64 b) { u64 r; udivmod(a, b, &r); return r; }

s64 __divdi3(s64 a, s64 b)
{
  int neg = (a < 0) != (b < 0);
  u64 q = udivmod(a < 0 ? (u64)0 - (u64)a : (u64)a, b < 0 ? (u64)0 - (u64)b : (u64)b, 0);
  return neg ? -(s64)q : (s64)q;
}

s64 __moddi3(s64 a, s64 b)
{
  u64 r;
  udivmod(a < 0 ? (u64)0 - (u64)a : (u64)a, b < 0 ? (u64)0 - (u64)b : (u64)b, &r);
  return a < 0 ? -(s64)r : (s64)r;
}

extern struct tm *__cdecl crt_localtime(const long *t) __asm__("_localtime");

struct tm *__cdecl _localtime32(const long *t) { return crt_localtime(t); }

BOOL WINAPI DllMainCRTStartup(HINSTANCE h, DWORD reason, LPVOID res)
{
  (void)h; (void)reason; (void)res;
  return TRUE;
}
