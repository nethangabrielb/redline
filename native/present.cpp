#include "present.h"
#include "PresentMonTraceConsumer.hpp"
#include "PresentMonTraceSession.hpp"
#include <algorithm>
#include <utility>
#include <process.h>
#include <objbase.h>

#pragma comment(lib, "advapi32")
#pragma comment(lib, "tdh")
#pragma comment(lib, "ole32")

static_assert(sizeof(RedlinePresent) == 24 && offsetof(RedlinePresent, flags) == 20);

namespace {
constexpr uint32_t gapLost = 1 | 8;
constexpr size_t capacity = PMTraceConsumer::PRESENTEVENT_CIRCULAR_BUFFER_SIZE;

// PresentData owns a bounded real-time completion ring. Its decoder itself
// allocates, takes mutexes, and can discard startup/incomplete events. Drain
// using its batch API, never holding a decoder lock across filtering or Blood.
// Process events are also dequeued so they cannot accumulate while playing.
struct Capture {
    PMTraceConsumer consumer;
    PMTraceSession session;
    TRACEHANDLE trace = INVALID_PROCESSTRACE_HANDLE;
    HANDLE thread = nullptr;
    uint32_t pid;
    std::vector<ProcessEvent> processes;
    std::vector<std::shared_ptr<PresentEvent>> events;
    RedlinePresent batch[capacity];
    size_t next = 0, end = 0;
    EtwStatus previous{};
    uint64_t pendingLoss = 0, uncertainThrough = 0, clock = 0;
    ULONGLONG nextDrain = 0, nextFlush = 0;

    // PresentData orders each chain independently. After session-wide loss,
    // reject intervals through detection and the first crossing per chain.
    // Eviction is conservative: it can add a gap, never erase one.
    struct Chain { uint64_t address, last; };
    Chain chains[64]{};
    unsigned victim = 0;

    explicit Capture(uint32_t target) : pid(target) {
        events.reserve(capacity);
        consumer.mFilteredProcessIds = true;
        consumer.AddTrackedProcessForFiltering(pid);
        consumer.mTrackFrameType = true;
        session.mPMConsumer = &consumer;
    }

    ~Capture() {
        // PMTraceSession::Stop operates on owned handles, never by name.
        session.Stop();
        if (thread) {
            WaitForSingleObject(thread, INFINITE);
            CloseHandle(thread);
        }
    }

    static unsigned __stdcall process(void* arg) {
        auto handle = static_cast<Capture*>(arg)->trace;
        auto status = ProcessTrace(&handle, 1, nullptr, nullptr);
        return status ? status : ERROR_BROKEN_PIPE;
    }

    DWORD start() {
        if (!consumer.hEventsReadyEvent) return ERROR_NOT_ENOUGH_MEMORY;
        GUID guid;
        if (FAILED(CoCreateGuid(&guid))) return ERROR_GEN_FAILURE;
        wchar_t name[64] = L"Redline-";
        if (!StringFromGUID2(guid, name + 8, 56)) return ERROR_INVALID_NAME;
        auto status = session.Start(nullptr, name);
        if (status) return status;
        if (session.mTimestampType != PMTraceSession::TIMESTAMP_TYPE_QPC) return ERROR_NOT_SUPPORTED;
        consumer.mDeferralTimeLimit = session.mTimestampFrequency.QuadPart / 10;
        trace = session.mTraceHandle; // immutable copy even if stop races startup
        thread = reinterpret_cast<HANDLE>(_beginthreadex(nullptr, 0, process, this, 0, nullptr));
        return thread ? ERROR_SUCCESS : ERROR_NOT_ENOUGH_MEMORY;
    }

    // Windows hands partly filled real-time buffers over only once a second.
    // Ask for ours every 100 ms so live readings stay current. Best effort:
    // events still arrive on the default timer when a flush is refused.
    void flush(ULONGLONG now) {
        if (now < nextFlush) return;
        nextFlush = now + 100;
        struct { EVENT_TRACE_PROPERTIES p; wchar_t name[MAX_PATH]; } props{};
        props.p.Wnode.BufferSize = sizeof props;
        props.p.LoggerNameOffset = offsetof(decltype(props), name);
        ControlTraceW(session.mSessionHandle, nullptr, &props.p, EVENT_TRACE_CONTROL_FLUSH);
    }

    void observeLoss(const EtwStatus& current) {
        // ETW reports cumulative 32-bit counts, not lost frame timestamps or
        // PIDs. Count indications (events, buffers and overflowed presents),
        // not an estimate of missing game frames. Counters can wrap.
        uint64_t delta = current.mEtwEventsLost - previous.mEtwEventsLost;
        delta += current.mEtwBuffersLost - previous.mEtwBuffersLost;
        delta += current.mNumOverflowedPresents - previous.mNumOverflowedPresents;
        previous = current;
        if (delta) {
            LARGE_INTEGER now;
            QueryPerformanceCounter(&now);
            uncertainThrough = now.QuadPart;
            pendingLoss += delta;
        }
    }

    void append(const PresentEvent& p, RedlinePresent* dest) {
        if (p.ProcessId != pid) return;
        if (p.IsLost || !p.PresentStartTime) {
            ++pendingLoss;
            uncertainThrough = std::max(uncertainThrough, p.PresentStartTime);
            if (!p.PresentStartTime) {
                LARGE_INTEGER now;
                QueryPerformanceCounter(&now);
                uncertainThrough = now.QuadPart;
                return;
            }
        }
        // Never fan a Present out into its displayed/generated copies. An
        // unannotated or discarded Present still contributes one timestamp.
        // Drivers without frame-type markers cannot identify generated calls.
        if (!p.Displayed.empty() && std::all_of(p.Displayed.begin(), p.Displayed.end(), [](auto& d) {
                return d.first == FrameType::Repeated || d.first == FrameType::Intel_XEFG ||
                       d.first == FrameType::AMD_AFMF;
            })) return;

        uint32_t flags = uint32_t(p.Runtime) << 8 | uint32_t(p.PresentMode) << 16 |
                         uint32_t(p.FinalState) << 24;
        if (uncertainThrough) {
            auto chain = std::find_if(std::begin(chains), std::end(chains), [&](auto& c) {
                return c.address == p.SwapChainAddress;
            });
            if (chain == std::end(chains)) {
                chain = &chains[victim++ % std::size(chains)];
                *chain = {p.SwapChainAddress, 0};
            }
            if (chain->last <= uncertainThrough || p.PresentStartTime <= uncertainThrough) flags |= gapLost;
            chain->last = p.PresentStartTime;
        }
        dest[end++] = {p.PresentStartTime, p.SwapChainAddress, pid, flags};
    }

    int32_t read(RedlinePresent* out, size_t count, DWORD wait, uint64_t* lost) {
        const auto deadline = GetTickCount64() + wait;
        while (next == end) {
            const auto now = GetTickCount64();
            flush(now);
            // Sample before draining: the clock must never pass undelivered frames.
            clock = session.mWatermark.load(std::memory_order_acquire);
            const auto left = now < deadline ? DWORD(deadline - now) : 0;
            // Coalesce decoder wakeups and ETW status queries to batches.
            // A nonblocking reader never waits for the next batch boundary.
            if (now < nextDrain) {
                if (!left) return 0;
                if (WaitForSingleObject(thread, std::min(left, DWORD(nextDrain - now))) == WAIT_TIMEOUT) continue;
            }
            HANDLE handles[] = {consumer.hEventsReadyEvent, thread};
            auto ready = WaitForMultipleObjects(2, handles, FALSE, left);
            if (ready == WAIT_TIMEOUT) return 0;
            if (ready == WAIT_FAILED) return -int32_t(GetLastError());
            if (ready == WAIT_OBJECT_0 + 1) {
                DWORD error;
                if (!GetExitCodeThread(thread, &error)) return -int32_t(GetLastError());
                return error <= INT32_MAX ? -int32_t(error) : -ERROR_GEN_FAILURE;
            }
            nextDrain = GetTickCount64() + 16;
            next = end = 0;
            consumer.DequeueProcessEvents(processes);
            processes.clear();
            consumer.DequeuePresentEvents(events);
            EtwStatus status{};
            if (!session.QueryEtwStatus(&status)) return -ERROR_INVALID_HANDLE;
            observeLoss(status);
            // Use Blood's buffer directly unless a partial read may need a tail.
            auto dest = events.size() <= count ? out : batch;
            for (const auto& p : events) append(*p, dest);
            events.clear();
            if (dest == out && end) {
                next = end;
                *lost = std::exchange(pendingLoss, 0);
                return int32_t(end);
            }
        }
        auto n = std::min(count, end - next);
        std::copy_n(batch + next, n, out);
        next += n;
        *lost = std::exchange(pendingLoss, 0);
        return int32_t(n);
    }
};

Capture* active = nullptr;
}

uint32_t redline_present_start(uint32_t pid) {
    if (!pid) return ERROR_INVALID_PARAMETER;
    if (active) return ERROR_BUSY;
    try {
        auto capture = std::make_unique<Capture>(pid);
        auto status = capture->start();
        if (!status) active = capture.release();
        return status;
    } catch (const std::bad_alloc&) {
        return ERROR_NOT_ENOUGH_MEMORY;
    }
}

int32_t redline_present_read(RedlinePresent* out, size_t count, uint32_t wait, uint64_t* status) {
    if (!out || !count || !status) return -ERROR_INVALID_PARAMETER;
    status[0] = status[1] = 0;
    if (!active) return -ERROR_INVALID_HANDLE;
    auto n = active->read(out, count, wait, status);
    status[1] = active->clock;
    return n;
}

void redline_present_stop() {
    delete std::exchange(active, nullptr);
}
