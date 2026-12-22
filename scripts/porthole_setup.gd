extends Node

signal finished(success: bool)

const INSTALL_DIR := "user://porthole"
const DOWNLOAD_URL := "https://github.com/SeStudio/porthole/releases/download/v4.0.0/porthole-4.0.0-windows-x86_64.zip"
const ARCHIVE_SHA256 := "fa50eed325f46ebbc5df94a96609153a6ef94a29ce2e1e2fe1d48f033f4c49da"
const ARCHIVE_BYTES := 45_767_702
const MAX_EXTRACTED_BYTES := 140 * 1024 * 1024
const DOWNLOAD_TIMEOUT := 120.0
const DOWNLOAD_NAME := "release.zip"
const STAGING_NAME := "contents"
const EXE_NAME := "porthole.exe"
const DLL_NAME := "steam_api64.dll"
const PACKAGE_FILES := [EXE_NAME, DLL_NAME, "LICENSE", "LICENSE-ASSETS", "third-party-licenses.txt", "install-steam-runtime.ps1"]

var _request: HTTPRequest
var _worker: Thread
var _work_dir := ""
var _deadline := 0
var _redirected := false
var _installing := false


func _ready() -> void:
	set_process(false)
	_request = HTTPRequest.new()
	_request.use_threads = true
	_request.accept_gzip = false
	_request.body_size_limit = ARCHIVE_BYTES
	_request.max_redirects = 0
	_request.request_completed.connect(_download_finished)
	add_child(_request)


func install() -> void:
	if _installing:
		return
	_installing = true
	var destination := ProjectSettings.globalize_path(INSTALL_DIR)
	if _package_present(destination):
		_finish.call_deferred(true)
		return
	if OS.get_name() != "Windows" or not OS.has_feature("x86_64") or _exists(destination):
		_finish.call_deferred(false)
		return
	var suffix := Crypto.new().generate_random_bytes(12).hex_encode()
	var path := ProjectSettings.globalize_path("user://.porthole-download-" + suffix)
	if suffix.is_empty() or DirAccess.make_dir_absolute(path) != OK:
		_finish.call_deferred(false)
		return
	_work_dir = path
	_deadline = Time.get_ticks_msec() + int(DOWNLOAD_TIMEOUT * 1000.0)
	_redirected = false
	_request.download_file = _work_dir.path_join(DOWNLOAD_NAME)
	_download(DOWNLOAD_URL)


func is_installing() -> bool:
	return _installing


func _download(url: String) -> void:
	var remaining := float(_deadline - Time.get_ticks_msec()) / 1000.0
	if remaining <= 0.0:
		_finish(false)
		return
	_request.timeout = remaining
	if _request.request(url) != OK:
		_finish(false)


func _download_finished(result: int, status: int, headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED and not _redirected:
		for header in headers:
			if header.get_slice(":", 0).to_lower() != "location":
				continue
			var url := header.substr(header.find(":") + 1).strip_edges()
			if url.begins_with("https://release-assets.githubusercontent.com/") or url.begins_with("https://objects.githubusercontent.com/"):
				_redirected = true
				_download(url)
				return
	if result != HTTPRequest.RESULT_SUCCESS or status != 200:
		_finish(false)
		return
	_worker = Thread.new()
	if _worker.start(_extract.bind(_work_dir)) != OK:
		_worker = null
		_finish(false)
		return
	set_process(true)


func _process(_delta: float) -> void:
	if _worker.is_alive():
		return
	var extracted: bool = _worker.wait_to_finish()
	_worker = null
	var destination := ProjectSettings.globalize_path(INSTALL_DIR)
	if extracted and not _exists(destination):
		DirAccess.rename_absolute(_work_dir.path_join(STAGING_NAME), destination)
	# If two games install at once, either one can publish the complete package.
	_finish(_package_present(destination))


func _finish(success: bool) -> void:
	set_process(false)
	_cleanup()
	_installing = false
	finished.emit(success)


func _exit_tree() -> void:
	if is_instance_valid(_request):
		_request.cancel_request()
	if _worker != null:
		_worker.wait_to_finish()
		_worker = null
	_cleanup()


func _cleanup() -> void:
	if _work_dir.is_empty():
		return
	_remove_tree(_work_dir)
	_work_dir = ""


static func _extract(work_dir: String) -> bool:
	var archive := work_dir.path_join(DOWNLOAD_NAME)
	var download := FileAccess.open(archive, FileAccess.READ)
	if download == null:
		return false
	var size := download.get_length()
	download.close()
	if size != ARCHIVE_BYTES or FileAccess.get_sha256(archive) != ARCHIVE_SHA256:
		return false
	var reader := ZIPReader.new()
	if reader.open(archive) != OK:
		return false
	var staging := work_dir.path_join(STAGING_NAME)
	var success := _extract_entries(reader, staging)
	reader.close()
	return success and _package_present(staging)


static func _extract_entries(reader: ZIPReader, directory: String) -> bool:
	var entries := reader.get_files()
	var seen := {}
	var extracted_bytes := 0
	for entry in entries:
		var folder := entry.ends_with("/")
		var name := entry.trim_suffix("/")
		if not _portable_path(name) or seen.has(name.to_lower()):
			return false
		seen[name.to_lower()] = true
		if name not in PACKAGE_FILES and not name.begins_with("licenses/") and name != "licenses":
			continue
		var target := directory.path_join(name)
		var parent := target if folder else target.get_base_dir()
		if DirAccess.make_dir_recursive_absolute(parent) != OK:
			return false
		if folder:
			continue
		var bytes := reader.read_file(entry)
		extracted_bytes += bytes.size()
		if bytes.is_empty() or extracted_bytes > MAX_EXTRACTED_BYTES:
			return false
		var output := FileAccess.open(target, FileAccess.WRITE)
		if output == null:
			return false
		output.store_buffer(bytes)
		output.flush()
		var error := output.get_error()
		output.close()
		if error != OK:
			return false
	return true


static func _portable_path(path: String) -> bool:
	for part in path.split("/"):
		if part.is_empty() or part.ends_with("."):
			return false
		for character in part:
			if not character in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.+-":
				return false
		var stem := part.get_slice(".", 0).to_upper()
		if stem in ["CON", "PRN", "AUX", "NUL"]:
			return false
		if stem.length() == 4 and (stem.begins_with("COM") or stem.begins_with("LPT")) and stem[3].is_valid_int():
			return false
	return true


static func _package_present(path: String) -> bool:
	return FileAccess.file_exists(path.path_join(EXE_NAME)) and FileAccess.file_exists(path.path_join(DLL_NAME))


static func _exists(path: String) -> bool:
	return DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path)


static func _remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.include_hidden = true
	for folder in directory.get_directories():
		var child := path.path_join(folder)
		if directory.is_link(folder):
			DirAccess.remove_absolute(child)
		else:
			_remove_tree(child)
	for file in directory.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
