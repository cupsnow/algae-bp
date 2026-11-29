/* EGL pbuffer readback: desktop OpenGL by default, ES 2 with --gles. */
#include <EGL/egl.h>
#include <GLES2/gl2.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>

#define EGL_OK(x) do { if (!(x)) { fprintf(stderr, "%s: EGL error 0x%x\n", #x, eglGetError()); goto out; } } while (0)
#define LOAD(ret, name, args) ret (GL_APIENTRY *name) args = (ret (GL_APIENTRY *) args)eglGetProcAddress(#name); if (!name) { fprintf(stderr, "missing %s\n", #name); goto out; }
int main(int argc, char **argv)
{
    int es = argc == 2 && !strcmp(argv[1], "--gles"), result = 1;
    EGLDisplay d = EGL_NO_DISPLAY;
    EGLContext ctx = EGL_NO_CONTEXT;
    EGLSurface s = EGL_NO_SURFACE;
    if (argc > 2 || (argc == 2 && !es)) { fprintf(stderr, "usage: %s [--gles]\n", argv[0]); return 2; }
    EGLint attrs[] = {EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_RENDERABLE_TYPE,
        es ? EGL_OPENGL_ES2_BIT : EGL_OPENGL_BIT,
        EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8, EGL_NONE};
    EGLint size[] = {EGL_WIDTH, 16, EGL_HEIGHT, 16, EGL_NONE};
    EGLint ca[] = {EGL_CONTEXT_CLIENT_VERSION, 2, EGL_NONE};
    EGLConfig config;
    EGLint n, major, minor;
    d = eglGetDisplay(EGL_DEFAULT_DISPLAY);
    EGL_OK(d != EGL_NO_DISPLAY);
    EGL_OK(eglInitialize(d, &major, &minor));
    EGL_OK(eglBindAPI(es ? EGL_OPENGL_ES_API : EGL_OPENGL_API));
    EGL_OK(eglChooseConfig(d, attrs, &config, 1, &n) && n == 1);
    s = eglCreatePbufferSurface(d, config, size);
    EGL_OK(s != EGL_NO_SURFACE);
    ctx = eglCreateContext(d, config, EGL_NO_CONTEXT, es ? ca : NULL);
    EGL_OK(ctx != EGL_NO_CONTEXT);
    EGL_OK(eglMakeCurrent(d, s, s, ctx));
    LOAD(const GLubyte *, glGetString, (GLenum));
    LOAD(void, glClearColor, (GLfloat, GLfloat, GLfloat, GLfloat));
    LOAD(void, glClear, (GLbitfield));
    LOAD(void, glReadPixels, (GLint, GLint, GLsizei, GLsizei, GLenum, GLenum, void *));
    LOAD(GLenum, glGetError, (void));
    printf("EGL %d.%d; %s\nrenderer: %s\n", major, minor, glGetString(GL_VERSION), glGetString(GL_RENDERER));
    const float colors[][4] = {{1,0,0,1}, {0,1,0,1}, {0,0,1,1}};
    for (unsigned k = 0; k < 3; k++) {
        unsigned char pixels[16 * 16 * 4];
        glClearColor(colors[k][0], colors[k][1], colors[k][2], 1);
        glClear(GL_COLOR_BUFFER_BIT);
        glReadPixels(0, 0, 16, 16, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
        GLenum error = glGetError();
        if (error != GL_NO_ERROR) { fprintf(stderr, "GL error 0x%x\n", error); goto out; }
        for (unsigned i = 0; i < sizeof pixels; i++) {
            int expected = (i % 4 == k || i % 4 == 3) ? 255 : 0;
            if (abs((int)pixels[i] - expected) > 1) { fprintf(stderr, "readback mismatch at %u: %u != %d\n", i, pixels[i], expected); goto out; }
        }
    }
    puts("PASS: three color clears and all 256 RGBA pixels checked per clear");
    result = 0;
out:
    if (d != EGL_NO_DISPLAY) {
        eglMakeCurrent(d, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        if (ctx != EGL_NO_CONTEXT) eglDestroyContext(d, ctx);
        if (s != EGL_NO_SURFACE) eglDestroySurface(d, s);
        eglTerminate(d);
    }
    return result;
}
