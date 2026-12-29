#!/usr/bin/env python3
# Turns a simulator upright or onto its side, through Xcode's device interaction tool. Runs on the builder.
# An iPad ignores an app's request to turn (tool/capture_input_states.sh's ORIENTATION turns an iPhone that way),
# so the device itself is turned; it stays turned until turned back.
# Usage: python3 tool/turn_simulator.py <simulator name or identifier> portrait|landscapeLeft|landscapeRight
import json
import subprocess
import sys
import time
import uuid

if len(sys.argv) != 3 or sys.argv[2] not in ("portrait", "landscapeLeft", "landscapeRight"):
    sys.exit("usage: turn_simulator.py <simulator> portrait|landscapeLeft|landscapeRight")
simulator, orientation = sys.argv[1:]
bridge = subprocess.Popen(["xcrun", "mcpbridge"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
request_count = 0


def send(method, parameters=None, expects_answer=True):
    global request_count
    message = {"jsonrpc": "2.0", "method": method}
    if parameters is not None:
        message["params"] = parameters
    if expects_answer:
        request_count += 1
        message["id"] = request_count
    bridge.stdin.write(json.dumps(message) + "\n")
    bridge.stdin.flush()
    while expects_answer:
        line = bridge.stdout.readline()
        if not line:
            sys.exit("Xcode's tools closed the connection")
        answer = json.loads(line)
        if answer.get("id") == request_count:
            return answer


def call(tool, arguments):
    answer = send("tools/call", {"name": tool, "arguments": arguments})
    text = "".join(part.get("text", "") for part in answer.get("result", {}).get("content", []))
    try:
        return json.loads(text)
    except ValueError:
        sys.exit(f"{tool}: {text or json.dumps(answer)}")


# Xcode's tool takes a name for any simulator whose name begins with it, so it is given the identifier.
listing = json.loads(subprocess.run(["xcrun", "simctl", "list", "devices", "-j"], capture_output=True, text=True, check=True).stdout)
identifiers = [device["udid"] for devices in listing["devices"].values() for device in devices
               if simulator in (device["name"], device["udid"]) and device.get("isAvailable", True)]
if len(identifiers) != 1:
    sys.exit(f"{len(identifiers)} simulators are named {simulator}")

send("initialize", {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "turn_simulator", "version": "1"}})
send("notifications/initialized", expects_answer=False)
# A simulator booted a moment ago "cannot be connected" yet, and a busy builder answers "The task timed out".
for attempt in range(6):
    # A session name used before answers "Session not found".
    session = call("DeviceInteractionStartSession", {"deviceIdentifier": identifiers[0], "sessionIdentifier": f"Turn {uuid.uuid4().hex[:8]}"})
    key = session.get("interactionSessionKey")
    if not key:
        sys.exit(f"no session for {simulator}: {json.dumps(session)[:300]}")
    turned = call("DeviceInteractionSynthesize", {"interactSessionKey": key, "interactionCommand": f"orientation {orientation}"})
    call("DeviceInteractionEndSession", {"interactionSessionKey": key})
    if turned.get("type") != "error":
        sys.exit(0)
    time.sleep(10)
sys.exit(f"{simulator} was not turned: {turned.get('data')}")
