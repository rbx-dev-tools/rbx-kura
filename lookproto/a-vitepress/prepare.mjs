// Prototype A only: copies docs/ into content/ (VitePress srcDir) and converts the
// MkDocs Material syntax of the copy. docs/ itself is never written.
//   !!! kind "Title"   -> ::: warning|info|tip|danger Title ... :::
//   ??? kind "Title"   -> ::: details Title ... :::
//   [x](y){ .md-button }        -> [x](y)
//   ](../spec/README.md)        -> ](https://github.com/.../blob/main/spec/README.md)
//   index.md                    -> ../home-a.md (the new home page)
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { dirname, join, posix, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, "../..");
const docs = join(root, "docs");
const out = join(here, "content");
const repo = "https://github.com/rbx-dev-tools/rbx-playerdata";

const KIND = { warning: "warning", danger: "danger", note: "info", info: "info", tip: "tip", example: "details" };

function convertAdmonitions(text) {
    const lines = text.split("\n");
    const result = [];
    let inside = false;
    let fence = false;
    for (const line of lines) {
        if (inside) {
            if (line.startsWith("    ") || line.trim() === "") {
                result.push(line.slice(4));
                continue;
            }
            while (result.length > 0 && result[result.length - 1].trim() === "") result.pop();
            result.push(":::", "");
            inside = false;
        }
        if (line.startsWith("```")) fence = !fence;
        // VitePress reads a line starting with `<word>` as HTML even inside a code span that
        // wraps onto it, and Vue then fails on the tag left open: join it to the line above.
        if (!fence && /^\s*<[a-z]+>/.test(line) && result.length > 0) {
            result[result.length - 1] += " " + line.trim();
            continue;
        }
        const match = !fence && line.match(/^(!!!|\?\?\?\+?) (\w+)(?: "(.*)")?\s*$/);
        if (match) {
            const kind = match[1] === "!!!" ? KIND[match[2]] ?? "info" : "details";
            result.push(`::: ${kind}${match[3] ? " " + match[3] : ""}`);
            inside = true;
            continue;
        }
        result.push(line);
    }
    if (inside) result.push(":::");
    return result.join("\n");
}

function convertLinks(text, pageDir) {
    return text
        .replace(/(\]\([^)\s]+\))\{[^}]*\}/g, "$1")
        .replace(/\]\(([^)\s:#/][^)\s]*)\)/g, (whole, target) => {
            const [path, fragment] = target.split("#");
            const resolved = resolve(pageDir, path);
            if (resolved === docs || resolved.startsWith(docs + "\\") || resolved.startsWith(docs + "/")) return whole;
            if (!existsSync(resolved)) throw new Error(`${pageDir}: link to ${target}, which does not exist`);
            const kind = statSync(resolved).isDirectory() ? "tree" : "blob";
            const rel = relative(root, resolved).split("\\").join(posix.sep);
            return `](${repo}/${kind}/main/${rel}${fragment ? "#" + fragment : ""})`;
        });
}

function walk(dir) {
    for (const name of readdirSync(dir)) {
        const path = join(dir, name);
        if (statSync(path).isDirectory()) walk(path);
        else if (name.endsWith(".md")) {
            const source = join(docs, relative(out, path));
            writeFileSync(path, convertLinks(convertAdmonitions(readFileSync(path, "utf8")), dirname(source)));
        }
    }
}

rmSync(out, { recursive: true, force: true });
cpSync(docs, out, { recursive: true, filter: (path) => !path.includes("stylesheets") });
cpSync(join(here, "../home-a.md"), join(out, "index.md"));
mkdirSync(join(out, "public"), { recursive: true });
cpSync(join(here, "../shared/logo.svg"), join(out, "public/logo.svg"));
walk(out);
console.log("content/ written from docs/");
