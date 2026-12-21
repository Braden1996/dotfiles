"use strict";

// Both platforms run the pinned updater in a fresh staging directory. Its
// archive extractor writes names from the download, and its HTTP client
// reuses request headers across redirects.
const fs = require("node:fs");
const path = require("node:path");
const https = require("node:https");
const root = fs.realpathSync(process.cwd());
delete process.env.FLOW_ICONS_LICENSE;
for (const method of ["mkdirSync", "rmSync", "writeFileSync"]) {
  const original = fs[method].bind(fs);
  fs[method] = (target, ...args) => {
    const resolved = path.resolve(String(target));
    if (resolved !== root && !resolved.startsWith(root + path.sep)) {
      throw new Error("Refusing write outside Flow Icons staging directory");
    }
    return original(target, ...args);
  };
}
const get = https.get;
https.get = (url, options, callback) => {
  const target = new URL(url);
  if (options?.headers?.authorization &&
      (target.origin !== "https://legit-i9lq.onrender.com" ||
       target.pathname !== "/flow-icons/version-3")) {
    throw new Error("Unexpected Flow Icons licence destination");
  }
  return get(url, options, callback);
};

const premium = process.argv[2] === "premium";
const key = premium ? fs.readFileSync(0, "utf8").trim() : "";
if (premium && !key) throw new Error("Missing Flow Icons licence");
process.argv[2] = key;
// The upstream updater echoes response bodies on failure. Don't expose them
// or accept a fallback to demo assets when a premium download fails.
const log = console.log;
console.log = (...args) => {
  const line = args.join(" ");
  if (line.includes("Using existing icons")) process.exit(1);
  if (!premium) log(...args);
};
if (premium) console.error = () => {};
require(path.join(root, "update-icons.cjs"));
