// One WebView2 window per request. No page automation, JavaScript bridge,
// external protocols or access to the user's normal browser profile.
#define COBJMACROS
#define UNICODE
#define _UNICODE
#include <windows.h>
#include <shellapi.h>
#include <shlwapi.h>
#include <winhttp.h>
#include <strsafe.h>
#include "WebView2.h"

static HWND window, status;
static ICoreWebView2Controller *controller;
static ICoreWebView2DownloadOperation *jobs[2];
static LPCWSTR page, folder, hint;
static BOOL arcade, pair;
static int result = 1;
static const UINT finish_message = WM_APP + 1;

static void finish(int code) { PostMessageW(window, finish_message, (WPARAM)code, 0); }
static BOOL suffix(LPCWSTR s, LPCWSTR end) {
    size_t a = wcslen(s), b = wcslen(end);
    return a >= b && !_wcsicmp(s + a - b, end);
}
static BOOL allowed(LPCWSTR url) {
    WCHAR host[256];
    URL_COMPONENTS c = {0};
    c.dwStructSize = sizeof c;
    c.lpszHostName = host;
    c.dwHostNameLength = ARRAYSIZE(host);
    c.dwUserNameLength = c.dwPasswordLength = (DWORD)-1;
    if (!url || !WinHttpCrackUrl(url, 0, 0, &c) || c.nScheme != INTERNET_SCHEME_HTTPS ||
        c.nPort != 443 || c.dwUserNameLength || c.dwPasswordLength) return FALSE;
    if (arcade) return !_wcsicmp(host,L"www.mamedev.org") || !_wcsicmp(host,L"mamedev.org");
    return !_wcsicmp(host,L"itch.io") || suffix(host,L".itch.io") ||
           suffix(host,L".itch.zone") || suffix(host,L".hwcdn.net");
}

// The handlers have process lifetime and run on the window's STA thread.
#define HANDLER(type, name, arg1, arg2) \
 static HRESULT STDMETHODCALLTYPE name##_query(type *self, REFIID iid, void **out) { \
   if (!out) return E_POINTER; *out = NULL; \
   if (!IsEqualIID(iid,&IID_IUnknown) && !IsEqualIID(iid,&IID_##type)) return E_NOINTERFACE; \
   *out = self; return S_OK; } \
 static ULONG STDMETHODCALLTYPE name##_ref(type *self) { (void)self; return 1; } \
 static HRESULT STDMETHODCALLTYPE name##_invoke(type *, arg1, arg2); \
 static type##Vtbl name##_vt = {name##_query, name##_ref, name##_ref, name##_invoke}; \
 static type name = {&name##_vt}; \
 static HRESULT STDMETHODCALLTYPE name##_invoke(type *self, arg1 first, arg2 second)

HANDLER(ICoreWebView2NavigationStartingEventHandler, navigation,
        ICoreWebView2 *, ICoreWebView2NavigationStartingEventArgs *) {
    LPWSTR url = NULL;
    ICoreWebView2NavigationStartingEventArgs_get_Uri(second,&url);
    if (!allowed(url)) ICoreWebView2NavigationStartingEventArgs_put_Cancel(second,TRUE);
    CoTaskMemFree(url);
    return S_OK;
}
HANDLER(ICoreWebView2NewWindowRequestedEventHandler, popup,
        ICoreWebView2 *, ICoreWebView2NewWindowRequestedEventArgs *) {
    LPWSTR url = NULL;
    ICoreWebView2NewWindowRequestedEventArgs_put_Handled(second,TRUE);
    ICoreWebView2NewWindowRequestedEventArgs_get_Uri(second,&url);
    if (allowed(url)) ICoreWebView2_Navigate(first,url);
    CoTaskMemFree(url);
    return S_OK;
}
HANDLER(ICoreWebView2DownloadStartingEventHandler, download,
        ICoreWebView2 *, ICoreWebView2DownloadStartingEventArgs *) {
    LPWSTR file = NULL, url = NULL;
    ICoreWebView2DownloadOperation *job = NULL;
    WCHAR target[1024];
    ICoreWebView2DownloadStartingEventArgs_get_DownloadOperation(second,&job);
    ICoreWebView2DownloadStartingEventArgs_get_ResultFilePath(second,&file);
    if (job) ICoreWebView2DownloadOperation_get_Uri(job,&url);
    LPCWSTR name = file ? PathFindFileNameW(file) : L"";
    int slot = pair && suffix(name,L".bin") ? 1 : 0;
    BOOL match = pair ? (slot || suffix(name,L".cue")) : suffix(name,L".zip");
    INT64 length = -1;
    if (job) ICoreWebView2DownloadOperation_get_TotalBytesToReceive(job,&length);
    if (!match || !allowed(url) || !job || jobs[slot] || *name==L'.' || wcschr(name,L':') ||
        length > (arcade ? 16 : 256)*1024*1024 ||
        FAILED(StringCchPrintfW(target,ARRAYSIZE(target),L"%s\\%s",folder,pair?name:L"source.zip")) ||
        PathFileExistsW(target) ||
        FAILED(ICoreWebView2DownloadStartingEventArgs_put_ResultFilePath(second,target)) ||
        FAILED(ICoreWebView2DownloadStartingEventArgs_put_Handled(second,TRUE))) {
        ICoreWebView2DownloadStartingEventArgs_put_Cancel(second,TRUE);
        if (job) ICoreWebView2DownloadOperation_Release(job);
        SetWindowTextW(status,L"请选择对应的游戏 ZIP 或配套的 CUE 与 BIN。");
    } else jobs[slot] = job;
    CoTaskMemFree(url);
    CoTaskMemFree(file);
    return S_OK;
}

static void check_downloads(void) {
    int done=0, running=0;
    INT64 amount=0;
    for (int i=0; i<2; ++i) {
        if (!jobs[i]) continue;
        COREWEBVIEW2_DOWNLOAD_STATE state;
        INT64 received=0;
        if (FAILED(ICoreWebView2DownloadOperation_get_State(jobs[i],&state)) ||
            state==COREWEBVIEW2_DOWNLOAD_STATE_INTERRUPTED) { finish(3); return; }
        ICoreWebView2DownloadOperation_get_BytesReceived(jobs[i],&received);
        amount += received;
        if (state==COREWEBVIEW2_DOWNLOAD_STATE_COMPLETED) ++done;
        else ++running;
    }
    if (amount > (arcade ? 16 : 256)*1024*1024) { finish(3); return; }
    if (done==(pair ? 2 : 1)) { finish(0); return; }
    if (running) {
        WCHAR info[100];
        StringCchPrintfW(info,ARRAYSIZE(info),L"正在下载 · %lld KB",amount/1024);
        SetWindowTextW(status,info);
    } else if (done) SetWindowTextW(status, jobs[0] ? L"已收到 CUE，请继续下载 BIN。" : L"已收到 BIN，请继续下载 CUE。");
}

static void resize(void) {
    RECT area;
    GetClientRect(window,&area);
    MoveWindow(status,14,8,area.right-28,42,TRUE);
    area.top=52;
    if (controller) ICoreWebView2Controller_put_Bounds(controller,area);
}
HANDLER(ICoreWebView2CreateCoreWebView2ControllerCompletedHandler, created,
        HRESULT, ICoreWebView2Controller *) {
    if (FAILED(first) || !second) { finish(2); return S_OK; }
    controller=second;
    ICoreWebView2Controller_AddRef(controller);
    ICoreWebView2 *web=NULL;
    ICoreWebView2_4 *v4=NULL;
    ICoreWebView2Settings *settings=NULL;
    EventRegistrationToken token;
    if (FAILED(ICoreWebView2Controller_get_CoreWebView2(controller,&web)) ||
        FAILED(ICoreWebView2_QueryInterface(web,&IID_ICoreWebView2_4,(void **)&v4)) ||
        FAILED(ICoreWebView2_4_add_DownloadStarting(v4,&download,&token)) ||
        FAILED(ICoreWebView2_add_NavigationStarting(web,&navigation,&token)) ||
        FAILED(ICoreWebView2_add_NewWindowRequested(web,&popup,&token))) {
        finish(2);
    } else {
        if (SUCCEEDED(ICoreWebView2_get_Settings(web,&settings))) {
            ICoreWebView2Settings_put_AreDevToolsEnabled(settings,FALSE);
            ICoreWebView2Settings_put_AreDefaultContextMenusEnabled(settings,FALSE);
            ICoreWebView2Settings_put_IsWebMessageEnabled(settings,FALSE);
            ICoreWebView2Settings_Release(settings);
        }
        resize();
        ICoreWebView2Controller_put_IsVisible(controller,TRUE);
        if (FAILED(ICoreWebView2_Navigate(web,page))) finish(3);
    }
    if (v4) ICoreWebView2_4_Release(v4);
    if (web) ICoreWebView2_Release(web);
    return S_OK;
}
HANDLER(ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler, ready,
        HRESULT, ICoreWebView2Environment *) {
    if (FAILED(first) || !second || FAILED(ICoreWebView2Environment_CreateCoreWebView2Controller(second,window,&created))) finish(2);
    return S_OK;
}

static LRESULT CALLBACK dispatch(HWND hwnd, UINT message, WPARAM w, LPARAM l) {
    if (message==finish_message) { result=(int)w; DestroyWindow(hwnd); return 0; }
    switch (message) {
    case WM_SIZE: if (status) resize(); return 0;
    case WM_TIMER: check_downloads(); return 0;
    case WM_DESTROY: PostQuitMessage(0); return 0;
    }
    return DefWindowProcW(hwnd,message,w,l);
}

int WINAPI wWinMain(HINSTANCE instance,HINSTANCE prev,LPWSTR cmd,int show) {
    int count=0;
    LPWSTR *args=CommandLineToArgvW(GetCommandLineW(),&count);
    if (count!=5) return 2;
    page=args[1]; folder=args[2]; hint=args[4];
    arcade=!wcscmp(args[3],L"arcade"); pair=!wcscmp(args[3],L"pair");
    if (!allowed(page) || (!arcade && !pair && wcscmp(args[3],L"disc")) ||
        wcsncmp(PathFindFileNameW(folder),L"site-",5) || !PathIsDirectoryW(folder)) return 2;
    WCHAR loader[1024], profile[1024];
    if (!GetModuleFileNameW(NULL,loader,ARRAYSIZE(loader)) || !PathRemoveFileSpecW(loader) ||
        FAILED(StringCchCatW(loader,ARRAYSIZE(loader),L"\\WebView2Loader.dll")) ||
        !GetEnvironmentVariableW(L"LOCALAPPDATA",profile,900) ||
        FAILED(StringCchCatW(profile,ARRAYSIZE(profile),L"\\StarArcade\\WebView2"))) return 2;
    HMODULE dll=LoadLibraryExW(loader,NULL,LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR|LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!dll || FAILED(CoInitializeEx(NULL,COINIT_APARTMENTTHREADED))) return 2;
    typedef HRESULT (STDAPICALLTYPE *Create)(PCWSTR,PCWSTR,ICoreWebView2EnvironmentOptions*,ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler*);
    Create create=(Create)GetProcAddress(dll,"CreateCoreWebView2EnvironmentWithOptions");
    if (!create) return 2;

    SetProcessDPIAware();
    WNDCLASSW wc={0};
    wc.lpfnWndProc=dispatch; wc.hInstance=instance;
    wc.lpszClassName=L"StarArcadeSource"; wc.hCursor=LoadCursorW(NULL,IDC_ARROW);
    wc.hbrBackground=(HBRUSH)(COLOR_WINDOW+1);
    if (!RegisterClassW(&wc)) return 2;
    int width=min(1000,GetSystemMetrics(SM_CXSCREEN)-32);
    int height=min(800,GetSystemMetrics(SM_CYSCREEN)-80);
    window=CreateWindowW(wc.lpszClassName,arcade?L"星火游戏厅 · MAME 官网":L"星火游戏厅 · itch.io",
        WS_OVERLAPPEDWINDOW,CW_USEDEFAULT,0,width,height,NULL,NULL,instance,NULL);
    if (!window) return 2;
    status=CreateWindowW(L"STATIC",hint,WS_CHILD|WS_VISIBLE,14,8,width-38,42,window,NULL,instance,NULL);
    SendMessageW(status,WM_SETFONT,(WPARAM)GetStockObject(DEFAULT_GUI_FONT),TRUE);
    ShowWindow(window,SW_SHOW);
    SetTimer(window,1,300,NULL);
    if (FAILED(create(NULL,profile,NULL,&ready))) return 2;
    MSG msg;
    while (GetMessageW(&msg,NULL,0,0)>0) { TranslateMessage(&msg); DispatchMessageW(&msg); }
    for (int i=0; i<2; ++i) if (jobs[i]) {
        if (result!=0) ICoreWebView2DownloadOperation_Cancel(jobs[i]);
        ICoreWebView2DownloadOperation_Release(jobs[i]);
    }
    if (controller) {
        ICoreWebView2Controller_Close(controller);
        ICoreWebView2Controller_Release(controller);
    }
    CoUninitialize();
    LocalFree(args);
    return result;
}
