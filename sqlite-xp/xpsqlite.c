/* SQLite for Windows XP.
   Newer SQLite uses three Vista+ things; here they are replaced with XP ones:
   - GetTickCount64: only a bit of randomness for the seed -> GetTickCount;
   - slim reader/writer locks (non-recursive mutexes, exclusive mode only)
     -> a small lock on an interlocked flag that yields the CPU while waiting. */
#include <windows.h>

static ULONGLONG WINAPI xpGetTickCount64(void) { return (ULONGLONG)GetTickCount(); }

static void xpInitializeSRWLock(SRWLOCK *l) { l->Ptr = 0; }

static BOOLEAN xpTryAcquireSRWLockExclusive(SRWLOCK *l)
{
  return InterlockedCompareExchangePointer(&l->Ptr, (PVOID)1, 0) == 0;
}

static void xpAcquireSRWLockExclusive(SRWLOCK *l)
{
  int n = 0;
  while (InterlockedCompareExchangePointer(&l->Ptr, (PVOID)1, 0) != 0)
    Sleep(++n < 64 ? 0 : 1);
}

static void xpReleaseSRWLockExclusive(SRWLOCK *l)
{
  InterlockedExchangePointer(&l->Ptr, 0);
}

#define GetTickCount64 xpGetTickCount64
#define InitializeSRWLock xpInitializeSRWLock
#define TryAcquireSRWLockExclusive xpTryAcquireSRWLockExclusive
#define AcquireSRWLockExclusive xpAcquireSRWLockExclusive
#define ReleaseSRWLockExclusive xpReleaseSRWLockExclusive
#include "sqlite3.c"
