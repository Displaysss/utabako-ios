"""Lets yt-dlp solve YouTube's JavaScript challenges with iOS JavaScriptCore."""
import ctypes

from yt_dlp.extractor.youtube.jsc._builtin.ejs import EJSBaseJCP
from yt_dlp.extractor.youtube.jsc.provider import JsChallengeProviderError, register_provider
from yt_dlp.extractor.youtube.pot._provider import BuiltinIEContentProvider

_JSC = ctypes.CDLL('/System/Library/Frameworks/JavaScriptCore.framework/JavaScriptCore')
_P = ctypes.c_void_p
for _name, _result, _args in (
    ('JSGlobalContextCreate', _P, [_P]),
    ('JSGlobalContextRelease', None, [_P]),
    ('JSStringCreateWithUTF8CString', _P, [ctypes.c_char_p]),
    ('JSStringRelease', None, [_P]),
    ('JSEvaluateScript', _P, [_P, _P, _P, _P, ctypes.c_int, ctypes.POINTER(_P)]),
    ('JSValueToStringCopy', _P, [_P, _P, ctypes.POINTER(_P)]),
    ('JSStringGetMaximumUTF8CStringSize', ctypes.c_size_t, [_P]),
    ('JSStringGetUTF8CString', ctypes.c_size_t, [_P, ctypes.c_char_p, ctypes.c_size_t]),
):
    _function = getattr(_JSC, _name)
    _function.restype = _result
    _function.argtypes = _args

_PRELUDE = '''var __out = [];
var console = {log: function () { __out.push(Array.prototype.join.call(arguments, ' ')); },
               warn: function () {}, error: function () {}, debug: function () {}};
'''


def _text(context, value):
    error = _P()
    string = _JSC.JSValueToStringCopy(context, value, ctypes.byref(error))
    if not string:
        return ''
    size = _JSC.JSStringGetMaximumUTF8CStringSize(string)
    buffer = ctypes.create_string_buffer(size)
    _JSC.JSStringGetUTF8CString(string, buffer, size)
    _JSC.JSStringRelease(string)
    return buffer.value.decode()


def _evaluate(source):
    context = _JSC.JSGlobalContextCreate(None)
    script = _JSC.JSStringCreateWithUTF8CString((_PRELUDE + source + "\n;__out.join('\\n')").encode())
    try:
        error = _P()
        value = _JSC.JSEvaluateScript(context, script, None, None, 1, ctypes.byref(error))
        if error.value:
            raise JsChallengeProviderError('JavaScriptCore: ' + _text(context, error))
        return _text(context, value)
    finally:
        _JSC.JSStringRelease(script)
        _JSC.JSGlobalContextRelease(context)


@register_provider
class UtabakoJCP(EJSBaseJCP, BuiltinIEContentProvider):
    PROVIDER_NAME = 'utabako'
    JS_RUNTIME_NAME = 'utabako'

    def is_available(self):
        return True

    def _run_js_runtime(self, stdin, /):
        return _evaluate(stdin)
