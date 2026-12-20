// Builds examples/triangle for wasm and runs it on a web page in headless
// Chrome. Checks the color in the middle of the canvas, that the page keeps
// getting new pictures, and that the program ends with status 0 once the page
// asks it to close. Then runs the parts of OpenGL that the triangle doesn't
// use. Needs ghul, Node.js 22 or later, and Chrome, which CHROME can name.

import { execFileSync, spawn } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";

const root = path.join(import.meta.dirname, "..");
const programs = { triangle: "examples/triangle", calls: "gl/tests/browser" };

for (const directory of Object.values(programs)) {
    execFileSync("ghul", ["build", "--target", "wasm"], { cwd: path.join(root, directory), stdio: "inherit" });
}

const PAGE = `<!doctype html>
<meta charset="utf-8">
<title>ghul-gui-gl</title>
<script type="module">
import { gl_page, gl_worker } from "/gl/host/browser.mjs";

const WORKER = \`
    const gl_worker = \${gl_worker};

    self.onmessage = async ({ data }) => {
        const { run } = await import(data.loader);
        const write = text => postMessage({ type: "text", text });

        const status = await run({
            module: data.module,
            externs: gl_worker(message => postMessage(message)),
            stdout: write,
            stderr: write
        });

        postMessage({ type: "ended", status });
    };\`;

// Runs a program. Once \`until(pixel)\` is true, asks it to close, or takes its
// context away if \`lose\` is true.
window.run_program = (directory, name, until, lose = false) => new Promise(resolve => {
    const url = file => new URL(\`/\${directory}/out/wasm/\${name}\${file}\`, location).href;
    const worker = new Worker(URL.createObjectURL(new Blob([WORKER], { type: "text/javascript" })));
    let canvas = null;
    let text = "";
    let closed = false;

    const page = gl_page({
        open: () => {
            // As a page that shows one window at a time gives up the last one.
            if (canvas) lose_context();

            canvas = document.createElement("canvas");
            document.body.append(canvas);

            return canvas;
        },
        closed: () => { closed = true; }
    });

    const lose_context = () => canvas.getContext("webgl").getExtension("WEBGL_lose_context").loseContext();

    const pixel = (x, y) => {
        const copy = document.createElement("canvas");

        copy.width = canvas.width;
        copy.height = canvas.height;

        const context = copy.getContext("2d");

        context.drawImage(canvas, 0, 0);

        return [...context.getImageData(x, y, 1, 1).data].slice(0, 3);
    };

    const look = setInterval(() => {
        if (canvas && until(pixel)) {
            clearInterval(look);

            if (lose) {
                lose_context();
            } else {
                page.ask_to_close();
            }
        }
    }, 50);

    worker.onmessage = ({ data }) => {
        if (page.receive(data)) return;

        if (data.type === "text") {
            text += data.text;
        } else {
            clearInterval(look);
            resolve({ status: data.status, text, closed, size: [canvas?.width, canvas?.height], middle: canvas && pixel(canvas.width / 2, canvas.height / 2) });
        }
    };

    worker.onerror = event => resolve({ failed: event.message, text });

    fetch(url(".wasm")).then(response => response.arrayBuffer()).then(module =>
        worker.postMessage({ module: new Uint8Array(module), loader: url(".mjs") }));
});

window.ready = true;
</script>`;

const TYPES = { ".mjs": "text/javascript", ".wasm": "application/wasm" };

const server = http.createServer((request, response) => {
    const file = path.join(root, path.normalize(new URL(request.url, "http://localhost").pathname));

    response.setHeader("Cross-Origin-Opener-Policy", "same-origin");
    response.setHeader("Cross-Origin-Embedder-Policy", "require-corp");

    if (request.url === "/") {
        response.setHeader("Content-Type", "text/html");
        response.end(PAGE);
    } else if (TYPES[path.extname(file)] && fs.existsSync(file)) {
        response.setHeader("Content-Type", TYPES[path.extname(file)]);
        response.end(fs.readFileSync(file));
    } else {
        response.writeHead(404).end();
    }
});

await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));

const profile = fs.mkdtempSync(path.join(os.tmpdir(), "ghul-gui-"));

const chrome = spawn(process.env.CHROME ?? "google-chrome", [
    "--headless=new", "--no-sandbox", "--no-first-run", "--password-store=basic", "--enable-unsafe-swiftshader",
    "--remote-debugging-port=0", `--user-data-dir=${profile}`, "about:blank"
], { stdio: ["ignore", "ignore", "pipe"] });

const timeout = setTimeout(() => finish("timed out"), 120_000);

function finish(problem) {
    clearTimeout(timeout);
    chrome.kill("SIGKILL");
    server.close();

    chrome.once("exit", () => {
        fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });

        if (problem) {
            console.error(`browser test failed: ${problem}`);
        }

        process.exit(problem ? 1 : 0);
    });
}

try {
    const port = await new Promise((resolve, reject) => {
        let text = "";

        chrome.once("error", reject);
        chrome.stderr.on("data", data => {
            text += data;

            const found = text.match(/ws:\/\/127\.0\.0\.1:(\d+)\//);

            if (found) resolve(found[1]);
        });
    });

    const url = encodeURIComponent(`http://127.0.0.1:${server.address().port}/`);
    const page = await (await fetch(`http://127.0.0.1:${port}/json/new?${url}`, { method: "PUT" })).json();

    const socket = new WebSocket(page.webSocketDebuggerUrl);
    const waiting = new Map();
    let last = 0;

    socket.onmessage = ({ data }) => {
        const message = JSON.parse(data);

        waiting.get(message.id)?.(message);
        waiting.delete(message.id);
    };

    await new Promise(resolve => { socket.onopen = resolve; });

    const send = (method, params) => new Promise(resolve => {
        waiting.set(++last, resolve);
        socket.send(JSON.stringify({ id: last, method, params }));
    });

    const evaluate = async expression => {
        const { result, error } = await send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true });

        // Chrome drops a question it's asked while the page is loading.
        if (error) {
            return undefined;
        }

        if (result.exceptionDetails) {
            throw new Error(result.exceptionDetails.exception?.description ?? result.exceptionDetails.text);
        }

        return result.result.value;
    };

    while (!await evaluate("window.ready === true")) {
        await new Promise(resolve => setTimeout(resolve, 100));
    }

    const check = (what, passed, seen) => {
        if (!passed) {
            throw new Error(`${what}: ${JSON.stringify(seen)}`);
        }

        console.log(what);
    };

    // The middle is an equal mix of the three corners however far the triangle
    // has turned, and a point near the edge is sometimes inside it.
    const triangle = await evaluate(`(() => {
        const colors = new Set();

        return run_program("${programs.triangle}", "triangle", pixel => colors.add(String(pixel(200, 60))).size > 2)
            .then(result => ({ ...result, colors: colors.size }));
    })()`);

    check("triangle drew the colors of its corners", triangle.middle?.every(part => part >= 80 && part <= 90), triangle);
    check("triangle turned", triangle.colors > 2, triangle);
    check("triangle quit when it was asked to", triangle.status === 0 && triangle.closed, triangle);

    const lost = await evaluate(`run_program("${programs.triangle}", "triangle", () => true, true)`);

    check("triangle quit when its context was lost", lost.status === 0 && lost.closed, lost);

    const calls = await evaluate(`run_program("${programs.calls}", "calls", () => false)`);

    check("every other call works", calls.status === 0 && calls.text === "passed\n", calls);
    finish(null);
} catch (problem) {
    finish(problem.stack);
}
