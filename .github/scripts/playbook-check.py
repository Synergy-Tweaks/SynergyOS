"""Static checks for the AME playbook. Read-only: parses files, runs nothing.

Fails on mistakes that are valid YAML but break (or silently skip) a tweak:
unknown actions/keys, options missing from playbook.conf, references to files
that are not in the repo, bad registry data, contradicting registry writes,
batch jumps to labels that do not exist, and security-lowering options that are
preselected.
"""
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import yaml

# Actions and keys this playbook uses today; COMMON keys are allowed on any action.
# Using another AME action or key? Add it here after checking the AME docs.
COMMON = {"option", "oobe", "iso", "weight", "errorAction", "wait", "runas", "exeDir"}
ACTIONS = {
    "powerShell": {"command"},
    "cmd": {"command"},
    "run": {"exe", "args"},
    "writeStatus": {"status"},
    "status": {"status"},
    "task": {"path"},
    "registryValue": {"path", "value", "type", "data", "operation"},
    "registryKey": {"path", "operation"},
    "appx": {"name", "type", "operation"},
    "service": {"name", "operation", "startup"},
    "scheduledTask": {"path", "operation"},
    "file": {"path"},
    "taskKill": {"name", "pathContains"},
    "download": {"url", "destination", "overwrite", "package"},
}
# Options that lower Windows security. They must never be preselected.
OPT_IN_ONLY = {"disable-defender", "disable-mitigations", "disable-vbs", "disable-uac"}
REG_TYPES = {"REG_SZ", "REG_EXPAND_SZ", "REG_MULTI_SZ", "REG_DWORD", "REG_QWORD", "REG_BINARY", "REG_NONE"}
HIVES = {"HKLM", "HKCU", "HKCR", "HKU", "HKEY_LOCAL_MACHINE", "HKEY_CURRENT_USER",
         "HKEY_CLASSES_ROOT", "HKEY_USERS"}
SCRIPT_REF = re.compile(r'"([^"]+\.(?:ps1|bat|cmd|reg))"|([^\s"\']+\.(?:ps1|bat|cmd|reg))\b', re.I)

errors = 0


def fail(path, line, message):
    global errors
    errors += 1
    print(f"::error file={path},line={line}::{message}")


class Action:
    def __init__(self, tag, line, args):
        self.tag, self.line, self.args = tag, line, args


class Loader(yaml.SafeLoader):
    """SafeLoader that keeps AME's custom tags and rejects duplicate keys."""

    def construct_mapping(self, node, deep=False):
        seen = set()
        for key_node, _ in node.value:
            key = self.construct_object(key_node, deep=True)
            if key in seen:
                raise yaml.constructor.ConstructorError(
                    None, None, f"duplicate key '{key}'", key_node.start_mark)
            seen.add(key)
        return super().construct_mapping(node, deep)


def construct_action(loader, suffix, node):
    args = loader.construct_mapping(node, deep=True) if isinstance(node, yaml.MappingNode) else None
    return Action(suffix.rstrip(":"), node.start_mark.line + 1, args)


Loader.add_multi_constructor("!", construct_action)


def check_registry(path, action):
    args, line = action.args, action.line
    if str(args.get("path", "")).split("\\")[0].upper() not in HIVES:
        fail(path, line, f"registry path must start with a hive such as HKLM: {args.get('path')}")
    if action.tag != "registryValue" or args.get("operation") == "delete":
        return
    kind, data = args.get("type"), args.get("data")
    if kind not in REG_TYPES:
        fail(path, line, f"registry type is missing or unknown: {kind}")
    if data is None:
        fail(path, line, f"registry value '{args.get('value')}' has no data")
    elif kind in ("REG_DWORD", "REG_QWORD"):
        try:
            number = int(str(data), 0)
        except ValueError:
            fail(path, line, f"{kind} data is not a number: {data}")
        else:
            bits = 32 if kind == "REG_DWORD" else 64
            if not -(1 << (bits - 1)) <= number < 1 << bits:
                fail(path, line, f"{kind} data does not fit in {bits} bits: {data}")


def check_playbook(files, documents):
    known = {name.lower() for name in files}
    conf = "src/playbook.conf"
    root = ET.parse(conf).getroot()
    if not (root.findtext("Version") or "").strip():
        fail(conf, 1, "<Version> is missing or empty")
    options = {(n.text or "").strip() for n in root.findall("./FeaturePages//Options/*/Name")}
    for page in root.findall("./FeaturePages/*[@DefaultOption]"):
        if page.get("DefaultOption") not in options:
            fail(conf, 1, f"DefaultOption '{page.get('DefaultOption')}' is not a defined option")
        if page.get("DefaultOption") in OPT_IN_ONLY:
            fail(conf, 1, f"'{page.get('DefaultOption')}' lowers security and must not be the default")
    for box in root.findall("./FeaturePages//CheckboxOption"):
        name = (box.findtext("Name") or "").strip()
        if name in OPT_IN_ONLY and (box.get("IsChecked") or "").lower() != "false":
            fail(conf, 1, f"'{name}' lowers security and must have IsChecked=\"false\"")
    for package in root.findall("./Software/Package[@Option]"):
        if package.get("Option") not in options:
            fail(conf, 1, f"Package Option '{package.get('Option')}' is not a defined option")

    writes = {}
    for path, document in documents.items():
        if not path.startswith("src/Configuration/"):
            continue
        actions = document.get("actions") if isinstance(document, dict) else None
        if not isinstance(actions, list):
            fail(path, 1, "playbook file has no 'actions' list")
            continue
        for action in actions:
            if not isinstance(action, Action) or action.args is None:
                fail(path, getattr(action, "line", 1), f"entry is not an action with arguments: {action}")
                continue
            tag, line, args = action.tag, action.line, action.args
            if tag not in ACTIONS:
                fail(path, line, f"unknown action '!{tag}'")
                continue
            for key in args.keys() - ACTIONS[tag] - COMMON:
                fail(path, line, f"unknown key '{key}' on !{tag}")

            option = args.get("option")
            if option is not None and str(option).lstrip("!") not in options:
                fail(path, line, f"option '{option}' is not defined in playbook.conf")

            if tag == "task":
                target = "src/Configuration/" + str(args.get("path")).replace("\\", "/")
                if target.lower() not in known:
                    fail(path, line, f"task file not found: {target}")
            elif tag in ("cmd", "powerShell") and args.get("exeDir"):
                for quoted, bare in SCRIPT_REF.findall(str(args.get("command", ""))):
                    name = (quoted or bare).replace("\\", "/").removeprefix("./")
                    if re.search(r"[%$:*]", name):
                        continue  # resolved at run time, not in the package
                    if f"src/executables/{name}".lower() not in known:
                        fail(path, line, f"script not found: src/Executables/{name}")
            elif tag in ("registryValue", "registryKey"):
                check_registry(path, action)

            if tag == "registryValue":
                key = (str(args.get("path")).lower(), str(args.get("value")).lower(), str(option))
                new = (args.get("operation"), args.get("type"), str(args.get("data")))
                old = writes.setdefault(key, (new, path, line))
                if old[0] != new:
                    fail(path, line, f"'{args.get('value')}' is set differently in {old[1]}:{old[2]} "
                                     f"({old[0][2]} there, {new[2]} here)")


def check_batch(path):
    lines = Path(path).read_text(encoding="utf-8", errors="replace").splitlines()
    labels = {m[1].lower() for text in lines if (m := re.match(r"\s*:([^\s:]+)", text))} | {"eof"}
    for number, text in enumerate(lines, 1):
        if re.match(r"\s*(::|@?rem\b)", text, re.I):
            continue
        for target in re.findall(r"\bgoto\s+:?([\w.-]+)|\bcall\s+:([\w.-]+)", text, re.I):
            label = target[0] or target[1]
            if label.lower() not in labels:
                fail(path, number, f"jump to missing label ':{label}'")


def main():
    listing = subprocess.run(["git", "ls-files", "-z"], capture_output=True, check=True).stdout
    files = [name for name in listing.decode("utf-8").split("\0") if name]
    documents = {}
    for name in files:
        if name.lower().endswith((".yml", ".yaml")):
            try:
                documents[name] = yaml.load(Path(name).read_text(encoding="utf-8-sig"), Loader=Loader)
            except (yaml.YAMLError, UnicodeDecodeError) as error:
                mark = getattr(error, "problem_mark", None)
                fail(name, mark.line + 1 if mark else 1, " ".join(str(error).split()))
        elif name.lower().endswith((".bat", ".cmd")):
            check_batch(name)
    check_playbook(files, documents)
    if errors:
        print(f"{errors} problem(s) found")
        return 1
    print(f"Playbook check OK: {len(documents)} YAML files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
