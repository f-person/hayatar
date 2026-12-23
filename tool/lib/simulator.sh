# What the simulator scripts share, for sourcing on the guest and on the macOS builder.
# Expects simulator_tools: the scripts folder of tup's ios-simulator skill as this machine sees it.
# The functions that call xcrun also expect simulator_name and run on the builder.
bundle_identifier=dev.fperson.hayatar
source "$simulator_tools/simulator_helpers.sh"

# Builds, installs and launches the app from the guest.
run_app_in_simulator() {
  bash "$simulator_tools/run_in_simulator.sh" "$1" hayatar "$bundle_identifier" "$2"
}

# Copies the skill's scripts to the builder, which cannot see the guest's copy, and prints the folder.
stage_simulator_tools() {
  tar -C "$simulator_tools" -cf - . | ssh -o BatchMode=yes builder 'folder="$(mktemp -d)" && tar -C "$folder" -xf - && echo "$folder"'
}

stop_app() { xcrun simctl terminate "$simulator_name" "$bundle_identifier" >/dev/null 2>&1 || true; }

# Sets keyboard_name, keyboard_kind (system: drawn by iOS, custom: an extension) and keyboard_language (the
# app's launch argument), and makes the keyboard the one iOS opens for its language.
select_keyboard() {
  local identifier language_key
  case "$1" in
    english) keyboard_name="iOS English" keyboard_kind=system keyboard_language=english language_key=en_US identifier="en_US@sw=QWERTY;hw=Automatic" ;;
    armenian) keyboard_name="iOS Armenian" keyboard_kind=system keyboard_language=armenian language_key=hy identifier="hy@sw=Armenian;hw=Automatic" ;;
    hayatar) keyboard_name="Hayatar" keyboard_kind=custom keyboard_language=armenian language_key=hy identifier="$bundle_identifier.Armenian" ;;
    rewrite) keyboard_name="Hayatar (new)" keyboard_kind=custom keyboard_language=armenian language_key=hy identifier="$bundle_identifier.HayatarKeyboard" ;;
    *) echo "unknown keyboard: $1" >&2; return 1 ;;
  esac
  use_simulator_keyboard "$simulator_name" "$language_key" "$identifier"
}
