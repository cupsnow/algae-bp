/* GLES 2 triangle rendering for the EGL pbuffer in test_display.c. */
#include <GLES2/gl2.h>
#include <math.h>
#include <stdio.h>

static GLint rotation;

static GLuint compile_shader(GLenum type, const char *source)
{
    GLuint shader = glCreateShader(type);
    GLint ok;
    glShaderSource(shader, 1, &source, NULL);
    glCompileShader(shader);
    glGetShaderiv(shader, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        char log[512] = "";
        glGetShaderInfoLog(shader, sizeof log, NULL, log);
        fprintf(stderr, "Shader compilation failed: %s\n", log);
        glDeleteShader(shader);
        return 0;
    }
    return shader;
}

int triangle_init(void)
{
    static const GLfloat vertices[][5] = {
        { 0.0f,  0.7f, 1, 0, 0},
        {-0.6f, -0.4f, 0, 1, 0},
        { 0.6f, -0.4f, 0, 0, 1},
    };
    GLuint vs = compile_shader(GL_VERTEX_SHADER,
        "attribute vec2 position; attribute vec3 color;"
        "uniform mat2 rotation; varying vec3 rgb;"
        "void main() { vec2 p = rotation * position;"
        "gl_Position = vec4(p.x * 0.75, p.y, 0.0, 1.0); rgb = color; }");
    GLuint fs = compile_shader(GL_FRAGMENT_SHADER,
        "precision mediump float; varying vec3 rgb;"
        "void main() { gl_FragColor = vec4(rgb, 1.0); }");
    if (!vs || !fs) return 1;
    GLuint program = glCreateProgram();
    glAttachShader(program, vs);
    glAttachShader(program, fs);
    glBindAttribLocation(program, 0, "position");
    glBindAttribLocation(program, 1, "color");
    glLinkProgram(program);
    glDeleteShader(vs);
    glDeleteShader(fs);
    GLint linked;
    glGetProgramiv(program, GL_LINK_STATUS, &linked);
    if (!linked) {
        char log[512] = "";
        glGetProgramInfoLog(program, sizeof log, NULL, log);
        fprintf(stderr, "Program link failed: %s\n", log);
        return 1;
    }
    glUseProgram(program);
    rotation = glGetUniformLocation(program, "rotation");
    GLuint buffer;
    glGenBuffers(1, &buffer);
    glBindBuffer(GL_ARRAY_BUFFER, buffer);
    glBufferData(GL_ARRAY_BUFFER, sizeof vertices, vertices, GL_STATIC_DRAW);
    glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, sizeof vertices[0], NULL);
    glVertexAttribPointer(1, 3, GL_FLOAT, GL_FALSE, sizeof vertices[0],
                          (const void *)(2 * sizeof(GLfloat)));
    glEnableVertexAttribArray(0);
    glEnableVertexAttribArray(1);
    GLenum error = glGetError();
    if (error != GL_NO_ERROR) fprintf(stderr, "Triangle setup: GL error 0x%x\n", error);
    return error != GL_NO_ERROR;
}

void triangle_draw(unsigned frame)
{
    float angle = frame * 0.065f;
    float c = cosf(angle), s = sinf(angle);
    const GLfloat matrix[] = {c, s, -s, c};
    glUniformMatrix2fv(rotation, 1, GL_FALSE, matrix);
    glClearColor(0.06f, 0.08f, 0.12f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);
    glDrawArrays(GL_TRIANGLES, 0, 3);
}
