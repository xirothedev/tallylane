#include "quickjs.h"
#include "bridge.h"
#include <stdbool.h>
#include <string.h>
#include <time.h>

typedef struct {
  ToolCallback callback;
  void *opaque;
  struct timespec start;
  bool interrupted;
} Run;
static int interrupt(JSRuntime *rt, void *opaque) {
  (void)rt;
  Run *run = opaque;
  struct timespec now;
  if (run->interrupted || clock_gettime(CLOCK_MONOTONIC, &now) != 0) {
    run->interrupted = true;
    return 1;
  }
  double elapsed = (double)(now.tv_sec - run->start.tv_sec) +
                   (double)(now.tv_nsec - run->start.tv_nsec) / 1e9;
  if (elapsed >= 2.0) run->interrupted = true;
  return run->interrupted;
}
static JSValue tool(JSContext *ctx, JSValueConst this_val, int argc, JSValueConst *argv) {
  (void)this_val;
  Run *run = JS_GetContextOpaque(ctx);
  if (!run || interrupt(JS_GetRuntime(ctx), run))
    return JS_ThrowTypeError(ctx, "Interrupted");
  const char *name = NULL, *arg = NULL;
  size_t name_len = 0, arg_len = 0;
  if (argc == 2 && JS_IsString(argv[0]) && JS_IsString(argv[1])) {
    name = JS_ToCStringLen(ctx, &name_len, argv[0]);
    arg = JS_ToCStringLen(ctx, &arg_len, argv[1]);
  }
  char out[1024];
  int n = run->callback(run->opaque, name, name_len, arg, arg_len, out, sizeof(out));
  if (name) JS_FreeCString(ctx, name);
  if (arg) JS_FreeCString(ctx, arg);
  if (interrupt(JS_GetRuntime(ctx), run) || n < 0 || (size_t)n >= sizeof(out))
    return JS_ThrowTypeError(ctx, "Tool request denied");
  return JS_NewStringLen(ctx, out, (size_t)n);
}
int quick_run(const char *source, size_t length, ToolCallback callback, void *opaque,
              char *output, size_t capacity) {
  if (!source || length > 4096 || !callback || !output || capacity < 2) return 1;
  Run run = {.callback = callback, .opaque = opaque};
  if (clock_gettime(CLOCK_MONOTONIC, &run.start) != 0) return 1;
  JSRuntime *rt = JS_NewRuntime();
  if (!rt) return 1;
  JS_SetMemoryLimit(rt, 8 * 1024 * 1024);
  JS_SetMaxStackSize(rt, 256 * 1024);
  JS_SetInterruptHandler(rt, interrupt, &run);
  JSContext *ctx = JS_NewContext(rt);
  if (!ctx) { JS_FreeRuntime(rt); return 1; }
  JS_SetContextOpaque(ctx, &run);
  JSValue global = JS_GetGlobalObject(ctx);
  if (JS_IsException(global)) {
    JS_FreeValue(ctx, global);
    JS_FreeContext(ctx); JS_FreeRuntime(rt); return 1;
  }
  JSValue function = JS_NewCFunction(ctx, tool, "tool", 2);
  if (JS_IsException(function)) {
    JS_FreeValue(ctx, function); JS_FreeValue(ctx, global);
    JS_FreeContext(ctx); JS_FreeRuntime(rt); return 1;
  }
  if (JS_SetPropertyStr(ctx, global, "tool", function) < 0) {
    JS_FreeValue(ctx, global);
    JS_FreeContext(ctx); JS_FreeRuntime(rt); return 1;
  }
  JS_FreeValue(ctx, global);
  JSValue result = JS_Eval(ctx, source, length, "<model>", JS_EVAL_TYPE_GLOBAL);
  int status = 2;
  if (!JS_IsException(result) && !run.interrupted) {
    size_t n = 0;
    const char *text = JS_ToCStringLen(ctx, &n, result);
    if (text && n < capacity && !interrupt(rt, &run)) {
      memcpy(output, text, n); output[n] = 0; status = 0;
    }
    if (text) JS_FreeCString(ctx, text);
  } else {
    JSValue exception = JS_GetException(ctx);
    JS_FreeValue(ctx, exception);
  }
  JS_FreeValue(ctx, result);
  JS_FreeContext(ctx);
  JS_FreeRuntime(rt);
  return status;
}
