/* Present a Mesa GLES pbuffer through DRM's fbdev emulation. */
#define _POSIX_C_SOURCE 200809L
#include <EGL/egl.h>
#include <GLES2/gl2.h>
#include <linux/fb.h>
#include <linux/kd.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include <time.h>

static volatile sig_atomic_t stopped;
#ifdef TRIANGLE
int triangle_init(void);
void triangle_draw(float seconds);
static double elapsed_seconds(struct timespec start, struct timespec now)
{
    return (double)(now.tv_sec-start.tv_sec)+(now.tv_nsec-start.tv_nsec)/1e9;
}
#endif
static void stop(int sig) { (void)sig; stopped = 1; }
static uint32_t channel(unsigned value, struct fb_bitfield field)
{
    if (!field.length) return 0;
    return ((value * ((1u << field.length) - 1u) + 127u) / 255u) << field.offset;
}
#define EGL_CHECK(x) do { if (!(x)) { fprintf(stderr, "%s: EGL error 0x%x\n", #x, eglGetError()); goto out; } } while (0)
int main(int argc, char **argv)
{
    int result=1, fd=-1, tty=-1, oldmode=-1;
    unsigned char *fb=MAP_FAILED, *saved=NULL;
    unsigned char *scanline=NULL;
    unsigned *source_x=NULL;
    struct fb_fix_screeninfo f;
    struct fb_var_screeninfo v;
    EGLDisplay d=EGL_NO_DISPLAY;
    EGLContext ctx=EGL_NO_CONTEXT;
    EGLSurface surface=EGL_NO_SURFACE;
    const char *path=argc > 1 ? argv[1] : "/dev/fb0";
    if (argc > 2) { fprintf(stderr,"usage: %s [/dev/fb0]\n",argv[0]); return 2; }
    fd=open(path,O_RDWR);
    if (fd < 0) { perror(path); fprintf(stderr,"Enable DRM_VIRTIO_GPU, DRM_VIRTIO_GPU_KMS and DRM_FBDEV_EMULATION in the guest kernel.\n"); goto out; }
    if (ioctl(fd,FBIOGET_FSCREENINFO,&f) || ioctl(fd,FBIOGET_VSCREENINFO,&v)) { perror("framebuffer info"); goto out; }
    unsigned bytes=v.bits_per_pixel/8;
    if (f.type != FB_TYPE_PACKED_PIXELS || f.visual != FB_VISUAL_TRUECOLOR ||
        (v.bits_per_pixel != 16 && v.bits_per_pixel != 24 && v.bits_per_pixel != 32) ||
        !v.xres || !v.yres || v.red.length > 8 || v.green.length > 8 || v.blue.length > 8 || v.transp.length > 8 ||
        v.red.offset+v.red.length > v.bits_per_pixel || v.green.offset+v.green.length > v.bits_per_pixel ||
        v.blue.offset+v.blue.length > v.bits_per_pixel || v.transp.offset+v.transp.length > v.bits_per_pixel ||
        v.red.msb_right || v.green.msb_right || v.blue.msb_right || v.transp.msb_right ||
        ((uint64_t)v.xoffset+v.xres)*bytes > f.line_length ||
        ((uint64_t)v.yoffset+v.yres)*f.line_length > f.smem_len) {
        fprintf(stderr,"unsupported framebuffer layout\n"); goto out;
    }
    fb=mmap(NULL,f.smem_len,PROT_READ|PROT_WRITE,MAP_SHARED,fd,0);
    if (fb == MAP_FAILED) { perror("mmap framebuffer"); goto out; }
    saved=malloc(f.smem_len);
    if (!saved) { perror("malloc"); goto out; }
    size_t row_bytes=(size_t)v.xres*bytes;
    scanline=malloc(row_bytes);
    source_x=calloc(v.xres,sizeof *source_x);
    if (!scanline || !source_x) { perror("framebuffer scanline allocation"); goto out; }
    for (unsigned x=0;x<v.xres;x++) source_x[x]=(uint64_t)x*320/v.xres;
    memcpy(saved,fb,f.smem_len);
    /* Suppress framebuffer console drawing while the sample owns the screen. */
    tty=open("/dev/tty0",O_RDWR);
    if (tty >= 0 && ioctl(tty,KDGETMODE,&oldmode) == 0) {
        if (ioctl(tty,KDSETMODE,KD_GRAPHICS)) { perror("KD_GRAPHICS"); goto out; }
    }
    setenv("EGL_PLATFORM","surfaceless",1);
    d=eglGetDisplay(EGL_DEFAULT_DISPLAY);
    EGL_CHECK(d != EGL_NO_DISPLAY);
    EGL_CHECK(eglInitialize(d,NULL,NULL));
    EGL_CHECK(eglBindAPI(EGL_OPENGL_ES_API));
    const EGLint attrs[]={EGL_SURFACE_TYPE,EGL_PBUFFER_BIT,EGL_RENDERABLE_TYPE,EGL_OPENGL_ES2_BIT,EGL_RED_SIZE,8,EGL_GREEN_SIZE,8,EGL_BLUE_SIZE,8,EGL_ALPHA_SIZE,8,EGL_NONE};
    const EGLint size[]={EGL_WIDTH,320,EGL_HEIGHT,240,EGL_NONE};
    const EGLint context[]={EGL_CONTEXT_CLIENT_VERSION,2,EGL_NONE};
    EGLConfig config;
    EGLint count;
    EGL_CHECK(eglChooseConfig(d,attrs,&config,1,&count) && count == 1);
    surface=eglCreatePbufferSurface(d,config,size);
    EGL_CHECK(surface != EGL_NO_SURFACE);
    ctx=eglCreateContext(d,config,EGL_NO_CONTEXT,context);
    EGL_CHECK(ctx != EGL_NO_CONTEXT);
    EGL_CHECK(eglMakeCurrent(d,surface,surface,ctx));
    printf("renderer: %s\nframebuffer: %.16s %ux%u %u bpp\n",glGetString(GL_RENDERER),f.id,v.xres,v.yres,v.bits_per_pixel);
    signal(SIGINT,stop); signal(SIGTERM,stop);
#ifdef TRIANGLE
    if (triangle_init()) goto out;
    puts("Showing GLES triangle (Ctrl-C to stop).");
    fflush(stdout);
    struct timespec start;
    clock_gettime(CLOCK_MONOTONIC,&start);
    while (!stopped) {
    struct timespec frame_start;
    clock_gettime(CLOCK_MONOTONIC,&frame_start);
    double elapsed=elapsed_seconds(start,frame_start);
    if (elapsed >= 10.0) break;
    triangle_draw((float)elapsed);
#else
    glEnable(GL_SCISSOR_TEST);
    for (unsigned i=0;i<8;i++) {
        glScissor((GLint)i*40,0,40,240);
        glClearColor((i&1)?1:0,(i&2)?1:0,(i&4)?1:0,1);
        glClear(GL_COLOR_BUFFER_BIT);
    }
#endif
    unsigned char pixels[320*240*4];
    glReadPixels(0,0,320,240,GL_RGBA,GL_UNSIGNED_BYTE,pixels);
    GLenum error=glGetError();
    if (error != GL_NO_ERROR) { fprintf(stderr,"GL error 0x%x\n",error); goto out; }
    /* Scale and vertically flip GL's bottom-up pixels into the visible fb area. */
    unsigned previous_y=240;
    for (unsigned y=0;y<v.yres;y++) {
        unsigned sy=239-(uint64_t)y*240/v.yres;
        if (sy != previous_y) {
            for (unsigned x=0;x<v.xres;x++) {
                const unsigned char *p=&pixels[(sy*320+source_x[x])*4];
                uint32_t pixel=channel(p[0],v.red)|channel(p[1],v.green)|channel(p[2],v.blue)|channel(p[3],v.transp);
                memcpy(scanline+(size_t)x*bytes,&pixel,bytes);
            }
            previous_y=sy;
        }
        size_t offset=(size_t)(y+v.yoffset)*f.line_length+(size_t)v.xoffset*bytes;
        memcpy(fb+offset,scanline,row_bytes);
    }
#ifdef TRIANGLE
    /* Include rendering and presentation in the frame interval. */
    struct timespec deadline=frame_start;
    deadline.tv_nsec+=16666667;
    if (deadline.tv_nsec >= 1000000000L) {
        deadline.tv_sec++;
        deadline.tv_nsec-=1000000000L;
    }
    if (!stopped) clock_nanosleep(CLOCK_MONOTONIC,TIMER_ABSTIME,&deadline,NULL);
    }
#else
    puts("Showing GLES color bars for 10 seconds (Ctrl-C to stop); restoring framebuffer afterward.");
    fflush(stdout);
    for (unsigned i=0;i<100 && !stopped;i++) {
        struct timespec delay={0,100000000};
        nanosleep(&delay,NULL);
    }
#endif
    result=0;
out:
    if (d != EGL_NO_DISPLAY) {
        eglMakeCurrent(d,EGL_NO_SURFACE,EGL_NO_SURFACE,EGL_NO_CONTEXT);
        if (ctx != EGL_NO_CONTEXT) eglDestroyContext(d,ctx);
        if (surface != EGL_NO_SURFACE) eglDestroySurface(d,surface);
        eglTerminate(d);
    }
    if (saved) memcpy(fb,saved,f.smem_len);
    if (tty >= 0) { if (oldmode >= 0) ioctl(tty,KDSETMODE,oldmode); close(tty); }
    free(saved);
    free(scanline);
    free(source_x);
    if (fb != MAP_FAILED) munmap(fb,f.smem_len);
    if (fd >= 0) close(fd);
    return result;
}
