#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <wrl/client.h>
#include <cstdio>
#include <cstdlib>
#include <cmath>
#include <vector>
using Microsoft::WRL::ComPtr;

static long long tick() {
    LARGE_INTEGER t;
    QueryPerformanceCounter(&t);
    return t.QuadPart;
}
static void check(HRESULT hr) {
    if (FAILED(hr)) throw hr;
}
static long long deadline;
static bool stop, discontinuity;
static LRESULT CALLBACK windowProc(HWND hwnd, UINT msg, WPARAM w, LPARAM l) {
    switch (msg) {
    case WM_TIMER:
        if (deadline && tick() >= deadline) {
            stop = true;
            SendMessage(hwnd, WM_CANCELMODE, 0, 0);
        }
        return 0;
    case WM_CLOSE: stop = true; return 0;
    case WM_ENTERSIZEMOVE: case WM_SIZE: discontinuity = true; break;
    }
    return DefWindowProc(hwnd, msg, w, l);
}

// A lattice of turning, flat-shaded bipyramids. The dense path adds a
// procedurally lit interference pattern evaluated at every covered pixel.
static const char scene[] = R"(
cbuffer Scene { float angle, aspect, offsetX, offsetY; }
struct Vertex { float4 pos : SV_Position; float3 color : COLOR; };
Vertex vs(uint i : SV_VertexID) {
    float3 ring[] = {float3(1,0,0),float3(0,0,1),float3(-1,0,0),float3(0,0,-1)};
    uint face = i / 3;
    float3 p = i%3 == 0 ? float3(0,(face < 4 ? 1 : -1),0) : ring[(face+i%3-1)%4];
    float c = cos(angle), s = sin(angle);
    p.xz = float2(c*p.x-s*p.z,s*p.x+c*p.z);
    p.yz = float2(.8*p.y-.6*p.z,.6*p.y+.8*p.z);
    float z = 3+p.z*.4;
    Vertex v;
#ifdef DENSE
    float scale = .32;
#else
    float scale = .12;
#endif
    v.pos = float4(float2(offsetX,offsetY)*z + scale*float2(p.x/aspect,p.y), .2+p.z*.12,z);
    v.color = lerp(float3(.04,.68,.87),float3(1,.26,.12),.5+.5*sin(angle+face*2.4));
    return v;
}
float4 ps(Vertex v) : SV_Target {
    float3 color = v.color;
#ifdef DENSE
    float2 a = .008*v.pos.xy;
    [loop] for (int i=0; i<384; ++i) {
        a = .87*a + .15*sin(a.yx*2.1+angle+.08*i);
        color += .001*cos(a.xyx+float3(0,2,4));
    }
#endif
    return float4(color,1);
}
)";
static ComPtr<ID3DBlob> compile(const char* entry, const char* profile, bool dense) {
    ComPtr<ID3DBlob> code, errors;
    D3D_SHADER_MACRO macros[] = {{"DENSE","1"},{nullptr,nullptr}};
    HRESULT hr = D3DCompile(scene, sizeof(scene)-1, nullptr, dense ? macros : nullptr,
        nullptr, entry, profile, D3DCOMPILE_OPTIMIZATION_LEVEL3, 0, &code, &errors);
    if (errors) fprintf(stderr, "%s", (char*)errors->GetBufferPointer());
    check(hr);
    return code;
}

struct Sample { long long enter, leave; HRESULT result; UINT width, height, gap; };
static int run(HWND hwnd, bool gpu, int warmup, int seconds, const wchar_t* path) {
    ComPtr<ID3D11Device> device;
    ComPtr<ID3D11DeviceContext> ctx;
    ComPtr<IDXGISwapChain> chain;
    DXGI_SWAP_CHAIN_DESC desc{};
    desc.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    desc.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
    desc.BufferCount = 2;
    desc.SampleDesc.Count = 1;
    desc.OutputWindow = hwnd;
    desc.Windowed = TRUE;
    desc.SwapEffect = DXGI_SWAP_EFFECT_FLIP_DISCARD;
    D3D_FEATURE_LEVEL level = D3D_FEATURE_LEVEL_11_0;
    check(D3D11CreateDeviceAndSwapChain(nullptr,D3D_DRIVER_TYPE_HARDWARE,nullptr,0,
        &level,1,D3D11_SDK_VERSION,&desc,&chain,&device,nullptr,&ctx));
    ComPtr<IDXGIFactory> factory;
    check(chain->GetParent(IID_PPV_ARGS(&factory)));
    check(factory->MakeWindowAssociation(hwnd,DXGI_MWA_NO_ALT_ENTER));
    auto vertex = compile("vs","vs_5_0",false), pixel = compile("ps","ps_5_0",gpu);
    ComPtr<ID3D11VertexShader> vs;
    ComPtr<ID3D11PixelShader> ps;
    check(device->CreateVertexShader(vertex->GetBufferPointer(),vertex->GetBufferSize(),nullptr,&vs));
    check(device->CreatePixelShader(pixel->GetBufferPointer(),pixel->GetBufferSize(),nullptr,&ps));
    ctx->VSSetShader(vs.Get(),nullptr,0);
    ctx->PSSetShader(ps.Get(),nullptr,0);
    ctx->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    D3D11_RASTERIZER_DESC rd{};
    rd.FillMode = D3D11_FILL_SOLID;
    rd.CullMode = D3D11_CULL_NONE;
    rd.DepthClipEnable = TRUE;
    ComPtr<ID3D11RasterizerState> raster;
    check(device->CreateRasterizerState(&rd,&raster));
    ctx->RSSetState(raster.Get());
    D3D11_BUFFER_DESC bd{16,D3D11_USAGE_DYNAMIC,D3D11_BIND_CONSTANT_BUFFER,D3D11_CPU_ACCESS_WRITE};
    ComPtr<ID3D11Buffer> params;
    check(device->CreateBuffer(&bd,nullptr,&params));
    ctx->VSSetConstantBuffers(0,1,params.GetAddressOf());
    ctx->PSSetConstantBuffers(0,1,params.GetAddressOf());
    ComPtr<ID3D11RenderTargetView> target;
    ComPtr<ID3D11DepthStencilView> depth;
    UINT width = 0, height = 0;
    std::vector<Sample> samples(524288);
    size_t count = 0;
    LARGE_INTEGER freq;
    QueryPerformanceFrequency(&freq);
    const auto start = tick(), begin = start + warmup*freq.QuadPart;
    deadline = begin + seconds*freq.QuadPart;
    if (!SetTimer(hwnd,1,250,nullptr)) throw E_FAIL;
    bool failed = false;
    for (;;) {
        MSG m;
        while (PeekMessage(&m,nullptr,0,0,PM_REMOVE)) DispatchMessage(&m);
        const auto now = tick();
        if (stop || now >= deadline) break;
        RECT r;
        if (!GetClientRect(hwnd,&r)) throw E_FAIL;
        if (IsIconic(hwnd) || !r.right || !r.bottom) {
            discontinuity = true;
            WaitMessage();
            continue;
        }
        if (width != UINT(r.right) || height != UINT(r.bottom)) {
            width = r.right; height = r.bottom;
            ctx->OMSetRenderTargets(0,nullptr,nullptr);
            target.Reset(); depth.Reset();
            check(chain->ResizeBuffers(0,width,height,DXGI_FORMAT_UNKNOWN,0));
            ComPtr<ID3D11Texture2D> buf, z;
            check(chain->GetBuffer(0,IID_PPV_ARGS(&buf)));
            check(device->CreateRenderTargetView(buf.Get(),nullptr,&target));
            D3D11_TEXTURE2D_DESC zd{width,height,1,1,DXGI_FORMAT_D24_UNORM_S8_UINT,{1,0},
                D3D11_USAGE_DEFAULT,D3D11_BIND_DEPTH_STENCIL};
            check(device->CreateTexture2D(&zd,nullptr,&z));
            check(device->CreateDepthStencilView(z.Get(),nullptr,&depth));
            D3D11_VIEWPORT vp{0,0,float(width),float(height),0,1};
            ctx->RSSetViewports(1,&vp);
            discontinuity = true;
        }
        ctx->OMSetRenderTargets(1,target.GetAddressOf(),depth.Get());
        const float bg[] = {.014f,.026f,.052f,1};
        ctx->ClearRenderTargetView(target.Get(),bg);
        ctx->ClearDepthStencilView(depth.Get(),D3D11_CLEAR_DEPTH,1,0);
        float t = float(double(now-start)/freq.QuadPart);
        // Many small, independently updated draws stress CPU submission.
        const int columns = gpu ? 18 : 40, rows = gpu ? 10 : 24;
        for (int j=0;j<rows;++j) for (int i=0;i<columns;++i) {
            D3D11_MAPPED_SUBRESOURCE map;
            check(ctx->Map(params.Get(),0,D3D11_MAP_WRITE_DISCARD,0,&map));
            float* p = static_cast<float*>(map.pData);
            p[0] = t*1.4f + i*.22f + j*.43f;
            p[1] = float(width)/height;
            p[2] = (2*i+1.f)/columns-1;
            p[3] = (2*j+1.f)/rows-1;
            ctx->Unmap(params.Get(),0);
            ctx->Draw(24,0);
        }
        auto enter = tick();
        if (enter >= deadline) break;
        HRESULT hr = chain->Present(0,0);
        auto leave = tick();
        if (enter >= begin) {
            samples[count++] = {enter,leave,hr,width,height,discontinuity ? 1u : 0u};
            if (count == samples.size()) { failed = true; break; }
        }
        discontinuity = hr != S_OK;
        if (FAILED(hr)) { fprintf(stderr,"Present failed: 0x%08lx\n",hr); failed = true; break; }
        if (hr == DXGI_STATUS_OCCLUDED) Sleep(20);
    }
    const bool incomplete = failed || tick() < deadline || count < 2;
    KillTimer(hwnd,1);
    ShowWindow(hwnd,SW_HIDE);
    FILE* out = nullptr;
    if (_wfopen_s(&out,path,L"wb")) { fputws(L"Cannot write output\n",stderr); return 1; }
    fprintf(out,"mode,pid,chain,hz,warmup_s,duration_s,begin_qpc,end_qpc,incomplete,index,enter_qpc,leave_qpc,hresult,width,height,gap_before\n");
    for (size_t i=0;i<count;++i) {
        auto& s = samples[i];
        fprintf(out,"%s,%lu,0x%p,%lld,%d,%d,%lld,%lld,%d,%zu,%lld,%lld,0x%08lx,%u,%u,%u\n",
            gpu ? "gpu":"cpu",GetCurrentProcessId(),chain.Get(),freq.QuadPart,warmup,seconds,begin,deadline,
            incomplete,i,s.enter,s.leave,s.result,s.width,s.height,s.gap);
    }
    bool error = ferror(out) != 0;
    if (fclose(out) || error) { fprintf(stderr,"Trace write failed\n"); return 1; }
    printf("pid=%lu chain=0x%p samples=%zu incomplete=%d\n",GetCurrentProcessId(),chain.Get(),count,incomplete);
    return incomplete ? 2 : 0;
}

static int number(const wchar_t* s, int low, int high) {
    wchar_t* end;
    long v = wcstol(s,&end,10);
    if (!*s || *end || v < low || v > high) throw E_INVALIDARG;
    return v;
}
int wmain(int argc,wchar_t** argv) try {
    bool gpu = false, activate = true;
    int width = 1280, height = 720, warmup = 5, seconds = 15;
    const wchar_t* path = L"build\\validation\\run.csv";
    for (int i=1;i<argc;++i) {
        auto key = argv[i];
        if (!wcscmp(key,L"--no-activate")) { activate = false; continue; }
        if (++i == argc) throw E_INVALIDARG;
        auto value = argv[i];
        if (!wcscmp(key,L"--mode") && (!wcscmp(value,L"gpu") || !wcscmp(value,L"cpu"))) gpu = !wcscmp(value,L"gpu");
        else if (!wcscmp(key,L"--width")) width = number(value,160,3840);
        else if (!wcscmp(key,L"--height")) height = number(value,120,2160);
        else if (!wcscmp(key,L"--seconds")) seconds = number(value,1,300);
        else if (!wcscmp(key,L"--warmup")) warmup = number(value,0,120);
        else if (!wcscmp(key,L"--output") && *value) path = value;
        else throw E_INVALIDARG;
    }
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    WNDCLASSW wc{};
    wc.lpfnWndProc = windowProc;
    wc.hInstance = GetModuleHandleW(nullptr);
    wc.hCursor = LoadCursorW(nullptr,IDC_ARROW);
    wc.lpszClassName = L"RedlineValidationClass";
    if (!RegisterClassW(&wc)) throw HRESULT_FROM_WIN32(GetLastError());
    RECT r{0,0,width,height};
    AdjustWindowRect(&r,WS_OVERLAPPEDWINDOW,FALSE);
    HWND hwnd = CreateWindowW(wc.lpszClassName,L"Redline validation workload",WS_OVERLAPPEDWINDOW,
        CW_USEDEFAULT,CW_USEDEFAULT,r.right-r.left,r.bottom-r.top,nullptr,nullptr,wc.hInstance,nullptr);
    if (!hwnd) throw HRESULT_FROM_WIN32(GetLastError());
    ShowWindow(hwnd,activate ? SW_SHOWNORMAL : SW_SHOWNOACTIVATE);
    int status = run(hwnd,gpu,warmup,seconds,path);
    DestroyWindow(hwnd);
    return status;
} catch (HRESULT hr) {
    fprintf(stderr,"Workload failed: 0x%08lx\n",hr);
    if (hr == E_INVALIDARG) fprintf(stderr,"--mode cpu|gpu --warmup 0..120 --seconds 1..300 --width 160..3840 --height 120..2160 --output file.csv [--no-activate]\n");
    return 1;
}
