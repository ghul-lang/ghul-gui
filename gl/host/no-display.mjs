// The functions a ghul-gui-gl program declares extern, for a host that doesn't
// have a display, which Node.js doesn't. Opening a window fails, and nothing
// else is called without one. A web page supplies its own: see browser.mjs.

export const gui_gl_open = () => 0;

const without_a_window = () => {
    throw new Error("there is no window");
};

export {
    without_a_window as gui_gl_show,
    without_a_window as gui_gl_wait_for_close,
    without_a_window as gui_gl_close,
    without_a_window as gui_gl_version,
    without_a_window as gui_gl_shading_language_version,
    without_a_window as gui_gl_create_program,
    without_a_window as gui_gl_problem,
    without_a_window as gui_gl_stage,
    without_a_window as gui_gl_create_buffer,
    without_a_window as gui_gl_attribute_location,
    without_a_window as gui_gl_uniform_location,
    without_a_window as gui_gl_use_program,
    without_a_window as gui_gl_vertex_attribute,
    without_a_window as gui_gl_uniform,
    without_a_window as gui_gl_uniform_matrix,
    without_a_window as gui_gl_enable,
    without_a_window as gui_gl_disable,
    without_a_window as gui_gl_clear_color,
    without_a_window as gui_gl_clear,
    without_a_window as gui_gl_draw
};
