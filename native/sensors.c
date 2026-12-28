// x64 ABI only: COM vtables, WDDM unions and embedded output pointers.
#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <winternl.h>
#include <stdlib.h>
#include <initguid.h>
#include <dxgi1_6.h>
#include <d3dkmthk.h>
#include <stdint.h>

IDXGIFactory6 *rl_sensor_factory(void) {
    IDXGIFactory6 *f = NULL;
    return SUCCEEDED(CreateDXGIFactory1(&IID_IDXGIFactory6, (void **)&f)) ? f : NULL;
}

void rl_sensor_release_factory(IDXGIFactory6 *f) { IDXGIFactory6_Release(f); }

int rl_sensor_adapter(IDXGIFactory6 *f, UINT index, DXGI_ADAPTER_DESC1 *desc) {
    IDXGIAdapter1 *a;
    HRESULT hr = IDXGIFactory6_EnumAdapterByGpuPreference(f, index,
        DXGI_GPU_PREFERENCE_HIGH_PERFORMANCE, &IID_IDXGIAdapter1, (void **)&a);
    if (FAILED(hr)) return -1;
    hr = IDXGIAdapter1_GetDesc1(a, desc);
    IDXGIAdapter1_Release(a);
    return SUCCEEDED(hr);
}

static LUID sensor_luid(uint64_t id) { return (LUID){(DWORD)id, (LONG)(id >> 32)}; }

int rl_sensor_counts(uint64_t id, ULONG *nodes, ULONG *segments) {
    D3DKMT_QUERYSTATISTICS q = {.Type = D3DKMT_QUERYSTATISTICS_ADAPTER, .AdapterLuid = sensor_luid(id)};
    if (D3DKMTQueryStatistics(&q) < 0) return 0;
    *nodes = q.QueryResult.AdapterInformation.NodeCount;
    *segments = q.QueryResult.AdapterInformation.NbSegments;
    return 1;
}

int64_t rl_sensor_node(uint64_t id, ULONG index) {
    D3DKMT_QUERYSTATISTICS q = {.Type = D3DKMT_QUERYSTATISTICS_NODE, .AdapterLuid = sensor_luid(id), .QueryNode.NodeId = index};
    if (D3DKMTQueryStatistics(&q) < 0) return -1;
    return q.QueryResult.NodeInformation.GlobalInformation.RunningTime.QuadPart;
}

int64_t rl_sensor_segment(uint64_t id, ULONG index, ULONG *aperture) {
    D3DKMT_QUERYSTATISTICS q = {.Type = D3DKMT_QUERYSTATISTICS_SEGMENT, .AdapterLuid = sensor_luid(id), .QuerySegment.SegmentId = index};
    if (D3DKMTQueryStatistics(&q) < 0) return -1;
    *aperture = q.QueryResult.SegmentInformation.Aperture;
    return q.QueryResult.SegmentInformation.BytesResident;
}

static int sensor_info(UINT handle, KMTQUERYADAPTERINFOTYPE type, void *data, UINT size) {
    D3DKMT_QUERYADAPTERINFO q = {handle, type, data, size};
    return D3DKMTQueryAdapterInfo(&q) >= 0;
}

int rl_sensor_address(UINT handle, D3DKMT_ADAPTERADDRESS *address) {
    return sensor_info(handle, KMTQAITYPE_ADAPTERADDRESS, address, sizeof *address);
}

uint64_t rl_sensor_driver(UINT handle) {
    D3DKMT_KMD_DRIVER_VERSION v = {0};
    return sensor_info(handle, KMTQAITYPE_KMD_DRIVER_VERSION, &v, sizeof v) ? v.DriverVersion.QuadPart : 0;
}

uint64_t rl_sensor_frequency(UINT handle) {
    D3DKMT_NODE_PERFDATA d = {0};
    return sensor_info(handle, KMTQAITYPE_NODEPERFDATA, &d, sizeof d) ? d.Frequency : 0;
}

int rl_sensor_perf(UINT handle, uint64_t *memory, ULONG *temp) {
    D3DKMT_ADAPTER_PERFDATA d = {0};
    if (!sensor_info(handle, KMTQAITYPE_ADAPTERPERFDATA, &d, sizeof d)) return 0;
    *memory = d.MemoryFrequency;
    *temp = d.Temperature;
    return 1;
}

// IGCL ctl_device_adapter_properties_t carries a pointer to a caller-owned LUID.
int rl_sensor_intel_id(int (*get)(void *, void *), void *device, uint64_t *id) {
    struct {
        uint32_t size;
        uint8_t version;
        void *device_id;
        uint32_t id_size, type, flags;
        uint64_t driver, firmware[3];
        uint32_t vendor, device, revision, eus, subslices, slices;
        char name[100];
        uint32_t properties, frequency;
        uint16_t subsystem, subsystem_vendor;
        uint8_t bdf[3];
        uint32_t xe_cores;
        char reserved[108];
    } p = {.size = sizeof p, .device_id = id, .id_size = sizeof *id};
    return get(device, &p) == 0 && p.type == 1;
}

// ADLX public C interface slots (ISystem.h and IPerformanceMonitoring.h).
typedef struct Adlx { FARPROC *vt; } Adlx;
#define ADLX(o, slot, ...) ((int (*)(Adlx *, __VA_ARGS__))((o)->vt[slot]))
void rl_sensor_adlx_release(Adlx *o) { ((LONG (*)(Adlx *))o->vt[1])(o); }
int rl_sensor_adlx_list(Adlx *sys, Adlx **list) { return ADLX(sys, 1, Adlx **)(sys, list); }
int rl_sensor_adlx_service(Adlx *sys, Adlx **service) { return ADLX(sys, 9, Adlx **)(sys, service); }
unsigned rl_sensor_adlx_size(Adlx *list) { return ((unsigned (*)(Adlx *))list->vt[3])(list); }
int rl_sensor_adlx_at(Adlx *list, unsigned index, Adlx **gpu) { return ADLX(list, 11, unsigned, Adlx **)(list, index, gpu); }
int rl_sensor_adlx_id(Adlx *gpu, unsigned *id) {
    const char *text;
    if (ADLX(gpu, 14, const char **)(gpu, &text) != 0 || !text) return 0;
    char *end;
    *id = strtoul(text, &end, 16);
    return end != text && !*end;
}
int rl_sensor_adlx_support(Adlx *service, Adlx *gpu, Adlx **support) {
    return ADLX(service, 21, Adlx *, Adlx **)(service, gpu, support);
}
int rl_sensor_adlx_supported(Adlx *support, unsigned slot, uint8_t *out) {
    return ADLX(support, slot, uint8_t *)(support, out);
}
int rl_sensor_adlx_current(Adlx *service, Adlx *gpu, Adlx **metrics) {
    return ADLX(service, 18, Adlx *, Adlx **)(service, gpu, metrics);
}
int rl_sensor_adlx_double(Adlx *metrics, unsigned slot, double *out) { return ADLX(metrics, slot, double *)(metrics, out); }
int rl_sensor_adlx_int(Adlx *metrics, unsigned slot, int *out) { return ADLX(metrics, slot, int *)(metrics, out); }
