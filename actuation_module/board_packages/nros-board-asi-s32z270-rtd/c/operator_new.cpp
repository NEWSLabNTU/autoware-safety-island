// Copyright (c) 2026, Arm Limited and contributors.
// SPDX-License-Identifier: Apache-2.0
//
// Route every allocation the image makes outside nano-ros -- C++ new/delete,
// the C malloc family, and newlib's own reentrant _malloc_r family -- through
// nano-ros's platform allocation funnel, nros_platform_alloc /
// nros_platform_dealloc. nano-ros, Cyclone DDS and lwIP already allocate there,
// so the image has ONE heap behind ONE funnel, and whatever allocator the
// FreeRTOS platform puts behind the funnel (heap_4's pvPortMalloc today; a
// constant-time TLSF backend is tracked upstream) serves all of it.
//
// arm-none-eabi libstdc++'s default operator new calls newlib malloc, which is
// backed by _sbrk. The Autoware controller allocates far more than newlib's
// small heap during construction (e.g. TrajectoryMsg reserves a ~22 KiB
// std::vector<TrajectoryPoint>), so the default operator new threw
// std::bad_alloc -> std::terminate -> abort while the FreeRTOS heap sat unused.
// The funnel is task-safe (heap_4 suspends the scheduler internally); like
// pvPortMalloc, it must not be called from an ISR.

#include <cstddef>
#include <cstdint>
#include <cstring>
#include <new>

// nano-ros platform funnel (nros-platform-freertos/src/platform.c).
extern "C" void *nros_platform_alloc(std::size_t size);
extern "C" void nros_platform_dealloc(void *ptr);

// ---- Over-aligned allocation support (C++17) ----
// The funnel only guarantees portBYTE_ALIGNMENT (8 bytes), but C++17
// over-aligned types — e.g. Eigen objects declared with
// EIGEN_MAKE_ALIGNED_OPERATOR_NEW — route through the align_val_t operator new
// forms and need 16/32/64-byte alignment. Without the overloads below,
// libstdc++ falls back to newlib malloc and its tiny 16 KiB heap (the exact
// failure the unaligned overrides above exist to avoid). We over-allocate from
// the same funnel and stash the real base pointer in the word just below
// the aligned block so the matching aligned delete can recover it.
namespace {
void *aligned_alloc_from_heap(std::size_t size, std::size_t alignment) noexcept
{
    if (alignment < alignof(std::max_align_t)) {
        alignment = alignof(std::max_align_t);
    }
    // Room for the worst-case alignment shift plus a back-pointer word.
    void *base = nros_platform_alloc(size + alignment + sizeof(void *));
    if (base == nullptr) {
        return nullptr;
    }
    auto raw = reinterpret_cast<std::uintptr_t>(base) + sizeof(void *);
    auto aligned = (raw + (alignment - 1U)) & ~static_cast<std::uintptr_t>(alignment - 1U);
    reinterpret_cast<void **>(aligned)[-1] = base;
    return reinterpret_cast<void *>(aligned);
}

void aligned_free_to_heap(void *p) noexcept
{
    if (p != nullptr) {
        nros_platform_dealloc(reinterpret_cast<void **>(p)[-1]);
    }
}
}  // namespace

void *operator new(std::size_t size)
{
    void *p = nros_platform_alloc(size != 0U ? size : 1U);
    if (p == nullptr) {
        throw std::bad_alloc();
    }
    return p;
}

void *operator new[](std::size_t size)
{
    return ::operator new(size);
}

void *operator new(std::size_t size, const std::nothrow_t &) noexcept
{
    return nros_platform_alloc(size != 0U ? size : 1U);
}

void *operator new[](std::size_t size, const std::nothrow_t &) noexcept
{
    return nros_platform_alloc(size != 0U ? size : 1U);
}

void operator delete(void *p) noexcept
{
    nros_platform_dealloc(p);
}

void operator delete[](void *p) noexcept
{
    nros_platform_dealloc(p);
}

// Sized deletes (C++14): the compiler may emit these instead of the unsized
// forms. the allocator tracks the block size itself, so the hint is ignored.
void operator delete(void *p, std::size_t) noexcept
{
    nros_platform_dealloc(p);
}

void operator delete[](void *p, std::size_t) noexcept
{
    nros_platform_dealloc(p);
}

void operator delete(void *p, const std::nothrow_t &) noexcept
{
    nros_platform_dealloc(p);
}

void operator delete[](void *p, const std::nothrow_t &) noexcept
{
    nros_platform_dealloc(p);
}

// ---- C malloc family ----
// The operator new/delete overrides above only cover C++ `new`. Eigen's
// aligned_malloc() (and any other std::malloc user) calls the C library malloc.
// Left to newlib, that is _sbrk's small static heap: MPC::generateMPCMatrix()
// allocates Eigen matrices larger than it, so malloc returned NULL -> Eigen
// threw std::bad_alloc -> std::terminate -> abort, parking the controller
// thread while the network threads kept answering ICMP. Route the C malloc
// family at the funnel too. An 8-byte header records the request size (for
// realloc) and keeps the returned pointer 8-byte aligned, since the funnel is
// 8-byte aligned.
namespace {
constexpr std::size_t kMallocHeader = 8U;
}

extern "C" {

void *malloc(std::size_t size)
{
    if (size > SIZE_MAX - kMallocHeader) {
        return nullptr;  // size + kMallocHeader would wrap; reject rather than under-allocate
    }
    void *raw = nros_platform_alloc(size + kMallocHeader);
    if (raw == nullptr) {
        return nullptr;
    }
    *static_cast<std::size_t *>(raw) = size;
    return static_cast<char *>(raw) + kMallocHeader;
}

void free(void *ptr)
{
    if (ptr != nullptr) {
        nros_platform_dealloc(static_cast<char *>(ptr) - kMallocHeader);
    }
}

void *calloc(std::size_t nmemb, std::size_t size)
{
    const std::size_t total = nmemb * size;
    if (size != 0U && total / size != nmemb) {
        return nullptr;  // multiplication overflow
    }
    void *p = malloc(total);
    if (p != nullptr) {
        std::memset(p, 0, total);
    }
    return p;
}

void *realloc(void *ptr, std::size_t size)
{
    if (ptr == nullptr) {
        return malloc(size);
    }
    if (size == 0U) {
        free(ptr);
        return nullptr;
    }
    const std::size_t old_size = *reinterpret_cast<std::size_t *>(static_cast<char *>(ptr) - kMallocHeader);
    void *np = malloc(size);
    if (np != nullptr) {
        std::memcpy(np, ptr, old_size < size ? old_size : size);
        free(ptr);
    }
    return np;
}

// newlib's internals do not call malloc: stdio (__smakebuf_r), float
// formatting (_dtoa_r / Balloc), and reent cleanup (_reclaim_reent) call the
// reentrant _malloc_r family directly, and newlib's own _malloc_r grows a
// second heap through _sbrk. Defining the family here keeps libc's allocator
// objects out of the link, so that traffic reaches the funnel too and _sbrk
// serves nothing (board_s32z2.c makes it refuse). The reent pointer is
// unused: the funnel is task-safe on its own.
struct _reent;

void *_malloc_r(struct _reent *, std::size_t size)
{
    return malloc(size);
}

void _free_r(struct _reent *, void *ptr)
{
    free(ptr);
}

void *_calloc_r(struct _reent *, std::size_t nmemb, std::size_t size)
{
    return calloc(nmemb, size);
}

void *_realloc_r(struct _reent *, void *ptr, std::size_t size)
{
    return realloc(ptr, size);
}

}  // extern "C"

// ---- Over-aligned operator new/delete (C++17, std::align_val_t) ----
// The throwing forms mirror the unaligned operator new above (throw on OOM).
// Whether to keep throwing on this target — where .ARM.exidx is an empty range
// so unwinding cannot run — is being decided separately; if that resolves to a
// non-throwing/abort policy, both these and the unaligned forms change together.
void *operator new(std::size_t size, std::align_val_t al)
{
    void *p = aligned_alloc_from_heap(size != 0U ? size : 1U, static_cast<std::size_t>(al));
    if (p == nullptr) {
        throw std::bad_alloc();
    }
    return p;
}

void *operator new[](std::size_t size, std::align_val_t al)
{
    return ::operator new(size, al);
}

void *operator new(std::size_t size, std::align_val_t al, const std::nothrow_t &) noexcept
{
    return aligned_alloc_from_heap(size != 0U ? size : 1U, static_cast<std::size_t>(al));
}

void *operator new[](std::size_t size, std::align_val_t al, const std::nothrow_t &) noexcept
{
    return aligned_alloc_from_heap(size != 0U ? size : 1U, static_cast<std::size_t>(al));
}

void operator delete(void *p, std::align_val_t) noexcept
{
    aligned_free_to_heap(p);
}

void operator delete[](void *p, std::align_val_t) noexcept
{
    aligned_free_to_heap(p);
}

void operator delete(void *p, std::size_t, std::align_val_t) noexcept
{
    aligned_free_to_heap(p);
}

void operator delete[](void *p, std::size_t, std::align_val_t) noexcept
{
    aligned_free_to_heap(p);
}

void operator delete(void *p, std::align_val_t, const std::nothrow_t &) noexcept
{
    aligned_free_to_heap(p);
}

void operator delete[](void *p, std::align_val_t, const std::nothrow_t &) noexcept
{
    aligned_free_to_heap(p);
}
