// The tests of tests/run_all.gd in VS Code's Testing panel. The list, the arguments and the
// time limits are read from its TESTS; each test runs in its own headless Godot, one after
// another, exactly as run_all.gd runs them.
const vscode = require("vscode");
const { spawn } = require("child_process");
const path = require("path");
const fs = require("fs");

const RUN_ALL = "tests/run_all.gd";
// A test whose script did not compile: Godot never quits by itself.
const SCRIPT_FAILED = 'Failed to load script "res://tests/';
// Failure messages shown per test.
const MESSAGES_SHOWN = 40;
// Tests at once when nelvarTests.parallel is not set (or its default is not registered yet).
const PARALLEL = 10;

function activate(context) {
	const folder = (vscode.workspace.workspaceFolders || []).find((f) =>
		fs.existsSync(path.join(f.uri.fsPath, RUN_ALL)));
	if (!folder) return;
	const root = folder.uri.fsPath;
	const controller = vscode.tests.createTestController("nelvarGodotTests", "Godot tests");
	context.subscriptions.push(controller);
	// test name -> { args, limit }
	const specs = new Map();

	const load = () => {
		specs.clear();
		const text = fs.readFileSync(path.join(root, RUN_ALL), "utf8");
		const block = text.slice(text.indexOf("const TESTS"));
		const items = [];
		for (const m of block.matchAll(/^\s*\["([\w/]+)",\s*\[(.*?)\],\s*(\d+)\],?\s*$/gm)) {
			const [, name, rawArgs, limit] = m;
			const args = [...rawArgs.matchAll(/"([^"]*)"/g)].map((a) => a[1]);
			specs.set(name, { args, limit: Number(limit) });
			const uri = vscode.Uri.file(path.join(root, "tests", `test_${script(name)}.gd`));
			const item = controller.createTestItem(name, name, uri);
			item.description = args.join(" ");
			item.range = new vscode.Range(0, 0, 0, 0);
			items.push(item);
		}
		controller.items.replace(items);
	};
	controller.resolveHandler = async () => load();
	controller.refreshHandler = async () => load();
	const watcher = vscode.workspace.createFileSystemWatcher(new vscode.RelativePattern(folder, RUN_ALL));
	watcher.onDidChange(load);
	context.subscriptions.push(watcher);

	controller.createRunProfile("Run", vscode.TestRunProfileKind.Run, async (request, token) => {
		if (controller.items.size === 0) load();
		const queue = [];
		const excluded = new Set((request.exclude || []).map((i) => i.id));
		(request.include || [...gather(controller.items)]).forEach((i) => {
			if (!excluded.has(i.id)) queue.push(i);
		});
		const run = controller.createTestRun(request);
		queue.forEach((i) => run.enqueued(i));
		// A pool: up to `parallel` tests at once, each taking the next one from the queue.
		const parallel = Math.max(1, vscode.workspace.getConfiguration("nelvarTests").get("parallel") || PARALLEL);
		run.appendOutput(`Nelvar tests: ${queue.length} tests, up to ${parallel} at once\r\n`);
		const worker = async () => {
			for (let item = queue.shift(); item; item = queue.shift()) {
				if (token.isCancellationRequested) { run.skipped(item); continue; }
				const spec = specs.get(item.id);
				run.started(item);
				const result = await execute(godotPath(), root, item.id, spec, token,
					(chunk) => run.appendOutput(chunk.replace(/\r?\n/g, "\r\n"), undefined, item));
				if (result.cancelled) { run.skipped(item); continue; }
				const verdict = result.killed || lastVerdict(result.text);
				if (result.code === 0 && verdict.startsWith("PASS")) {
					run.passed(item, result.ms);
				} else {
					run.failed(item, failureMessages(root, verdict, result), result.ms);
				}
			}
		};
		await Promise.all(Array.from({ length: parallel }, worker));
		run.end();
	}, true);
}

function* gather(collection) {
	for (const [, item] of collection) yield item;
}

// The test's script: "void" for "void/walks1" (a part of a long test run on its own).
function script(name) {
	return name.split("/")[0];
}

function godotPath() {
	const own = vscode.workspace.getConfiguration("nelvarTests").get("godotPath");
	const tools = vscode.workspace.getConfiguration("godotTools").get("editorPath.godot4");
	return own || tools || "godot";
}

// Runs one test: { code, text, ms, killed: "" or why, cancelled }.
function execute(godot, root, name, spec, token, output) {
	return new Promise((resolve) => {
		const args = ["--headless", "--path", root, "--script", `res://tests/test_${script(name)}.gd`, "--", ...spec.args];
		output(`$ ${godot} ${args.join(" ")}\n\n`);
		const begun = Date.now();
		let text = "";
		let killed = "";
		let cancelled = false;
		const child = spawn(godot, args, { cwd: root });
		const kill = (why) => {
			if (killed || child.exitCode !== null) return;
			killed = why;
			child.kill("SIGKILL");
		};
		const timer = setTimeout(() => kill(`FAIL: still running after ${spec.limit} s (killed)`), spec.limit * 1000);
		const cancel = token.onCancellationRequested(() => { cancelled = true; kill("cancelled"); });
		const take = (data) => {
			const chunk = data.toString();
			text += chunk;
			output(chunk);
			if (text.includes(SCRIPT_FAILED)) kill("FAIL: the script did not compile (killed)");
		};
		child.stdout.on("data", take);
		child.stderr.on("data", take);
		const done = (code) => {
			clearTimeout(timer);
			cancel.dispose();
			resolve({ code: killed ? -1 : code, text, ms: Date.now() - begun, killed, cancelled });
		};
		child.on("error", (error) => { text += `\n${error.message}\n`; output(`\n${error.message}\n`); done(-1); });
		child.on("close", done);
	});
}

// The test's own last PASS or FAIL line.
function lastVerdict(text) {
	const lines = text.split("\n").map((l) => l.trim()).reverse();
	return lines.find((l) => l.startsWith("PASS") || l.startsWith("FAIL")) || "(no PASS/FAIL line)";
}

// The verdict, then every error Godot printed: each placed at its res:// line when that
// line is not in the shared test support (whose push_error says nothing about where).
function failureMessages(root, verdict, result) {
	const messages = [new vscode.TestMessage(`${verdict}  (exit ${result.code})`)];
	const lines = result.text.split("\n");
	for (let i = 0; i < lines.length && messages.length <= MESSAGES_SHOWN; i++) {
		const m = lines[i].match(/^\s*(?:SCRIPT )?ERROR:\s*(.*)$/);
		if (!m) continue;
		const message = new vscode.TestMessage(m[1]);
		const at = (lines[i + 1] || "").match(/at:.*\(res:\/\/([^:)]+):(\d+)\)/);
		if (at && !at[1].startsWith("tests/support/")) {
			message.location = new vscode.Location(vscode.Uri.file(path.join(root, at[1])),
				new vscode.Position(Number(at[2]) - 1, 0));
		}
		messages.push(message);
	}
	return messages;
}

module.exports = { activate, deactivate() {} };
