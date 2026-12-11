#include "TallylaneCodeBridge.h"

#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif

#if defined(TALLYLANE_SYNTHETIC_CODE_MODE) && \
    (!defined(__APPLE__) || ((!TARGET_OS_IPHONE || TARGET_OS_SIMULATOR) && !TARGET_OS_MACCATALYST))
#include "quickjs.h"
#include <stdbool.h>
#include <string.h>
#include <time.h>

typedef struct {
    TLCodeTool callback;
    void *opaque;
    struct timespec start;
    bool interrupted;
} TLRun;

static int tl_interrupt(JSRuntime *runtime, void *opaque)
{
    (void)runtime;
    TLRun *run = opaque;
    struct timespec now;
    if (run->interrupted || clock_gettime(CLOCK_MONOTONIC, &now) != 0) {
        run->interrupted = true;
        return 1;
    }
    double elapsed = (double)(now.tv_sec - run->start.tv_sec) +
                     (double)(now.tv_nsec - run->start.tv_nsec) / 1e9;
    if (elapsed >= 2.0)
        run->interrupted = true;
    return run->interrupted;
}

static JSValue tl_tool(JSContext *context, JSValueConst this_value, int argc, JSValueConst *argv)
{
    (void)this_value;
    TLRun *run = JS_GetContextOpaque(context);
    if (!run || tl_interrupt(JS_GetRuntime(context), run))
        return JS_ThrowTypeError(context, "Interrupted");

    const char *name = NULL, *argument = NULL;
    size_t name_length = 0, argument_length = 0;
    if (argc == 2 && JS_IsString(argv[0]) && JS_IsString(argv[1])) {
        name = JS_ToCStringLen(context, &name_length, argv[0]);
        argument = JS_ToCStringLen(context, &argument_length, argv[1]);
    }
    char output[1024];
    int count = run->callback(run->opaque, name, name_length, argument, argument_length,
                              output, sizeof(output));
    if (name)
        JS_FreeCString(context, name);
    if (argument)
        JS_FreeCString(context, argument);
    if (tl_interrupt(JS_GetRuntime(context), run) || count < 0 || (size_t)count >= sizeof(output))
        return JS_ThrowTypeError(context, "Tool request denied");
    return JS_NewStringLen(context, output, (size_t)count);
}

int tl_code_run(const char *source, size_t length, TLCodeTool callback, void *opaque,
                char *output, size_t capacity)
{
    if (!source || length > 4096 || !callback || !output || capacity < 2)
        return 1;
    TLRun run = { .callback = callback, .opaque = opaque };
    if (clock_gettime(CLOCK_MONOTONIC, &run.start) != 0)
        return 1;
    JSRuntime *runtime = JS_NewRuntime();
    if (!runtime)
        return 1;
    JS_SetMemoryLimit(runtime, 8 * 1024 * 1024);
    JS_SetMaxStackSize(runtime, 256 * 1024);
    JS_SetCanBlock(runtime, false);
    JS_SetInterruptHandler(runtime, tl_interrupt, &run);
    JSContext *context = JS_NewContext(runtime);
    if (!context) {
        JS_FreeRuntime(runtime);
        return 1;
    }
    JS_SetContextOpaque(context, &run);
    JSValue global = JS_GetGlobalObject(context);
    if (JS_IsException(global)) {
        JS_FreeValue(context, global);
        JS_FreeContext(context);
        JS_FreeRuntime(runtime);
        return 1;
    }
    JSValue function = JS_NewCFunction(context, tl_tool, "tool", 2);
    if (JS_IsException(function)) {
        JS_FreeValue(context, function);
        JS_FreeValue(context, global);
        JS_FreeContext(context);
        JS_FreeRuntime(runtime);
        return 1;
    }
    if (JS_SetPropertyStr(context, global, "tool", function) < 0) {
        JS_FreeValue(context, global);
        JS_FreeContext(context);
        JS_FreeRuntime(runtime);
        return 1;
    }
    JS_FreeValue(context, global);
    JSValue result = JS_Eval(context, source, length, "<synthetic>", JS_EVAL_TYPE_GLOBAL);
    int status = 2;
    if (!JS_IsException(result) && !run.interrupted && !JS_IsJobPending(runtime) &&
        JS_IsNumber(result)) {
        size_t count = 0;
        const char *text = JS_ToCStringLen(context, &count, result);
        if (text && count < capacity && !tl_interrupt(runtime, &run)) {
            memcpy(output, text, count);
            output[count] = 0;
            status = 0;
        }
        if (text)
            JS_FreeCString(context, text);
    } else if (JS_IsException(result)) {
        JSValue exception = JS_GetException(context);
        JS_FreeValue(context, exception);
    }
    JS_FreeValue(context, result);
    JS_FreeContext(context);
    JS_FreeRuntime(runtime);
    return status;
}
#else
int tl_code_run(const char *source, size_t length, TLCodeTool callback, void *opaque,
                char *output, size_t capacity)
{
    (void)source;
    (void)length;
    (void)callback;
    (void)opaque;
    (void)output;
    (void)capacity;
    return 3;
}
#endif
