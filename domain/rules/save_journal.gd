extends RefCounted

static func hash_bytes(bytes: PackedByteArray) -> PackedByteArray:
 var digest=HashingContext.new();digest.start(HashingContext.HASH_SHA256);digest.update(bytes);return digest.finish()
static func prepare(engine,path: String) -> Dictionary:
 var prior=engine.persistence_cache.get(path,{})
 if prior.get("epoch",-1)!=engine.persistence_epoch:
  prior={"epoch":engine.persistence_epoch,"path":path+".history."+str(Time.get_unix_time_from_system())+"."+str(Time.get_ticks_usec()),"offset":0,"events":0,"commands":0,"receipt_keys":{},"chain":""}
 var next=prior.duplicate(true);var receipts={}
 for key in engine.receipts:
  if not next.receipt_keys.has(key):receipts[key]=engine.receipts[key];next.receipt_keys[key]=true
 var events=engine.events.slice(int(prior.events));var commands=engine.command_log.slice(int(prior.commands))
 if not events.is_empty() or not receipts.is_empty() or not commands.is_empty() or int(prior.offset)==0:
  var raw=var_to_bytes({"events":events,"receipts":receipts,"command_log":commands})
  var payload=PackedByteArray();payload.resize(8);payload.encode_u64(0,raw.size());payload.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
  var digest=hash_bytes(payload);var header=PackedByteArray();header.resize(8);header.encode_u64(0,payload.size());var chunk=header+digest+payload
  var file=FileAccess.open(str(prior.path),FileAccess.READ_WRITE if FileAccess.file_exists(str(prior.path)) else FileAccess.WRITE_READ)
  if file==null:return {"error":FileAccess.get_open_error()}
  file.seek(int(prior.offset));file.store_buffer(chunk);file.flush();file.seek(int(prior.offset));var verified=file.get_buffer(chunk.size());file.close()
  if verified!=chunk:return {"error":ERR_FILE_CORRUPT}
  next.offset=int(prior.offset)+chunk.size();next.chain=(str(prior.chain)+digest.hex_encode()).sha256_text()
 next.events=engine.events.size();next.commands=engine.command_log.size()
 return {"error":OK,"cache":next,"body":{"state":engine.normalize_numbers(engine.state),"spell_history":engine.spell_history,"journal":{"path":next.path,"offset":next.offset,"events":next.events,"commands":next.commands,"receipts":next.receipt_keys.size(),"chain":next.chain}}}
static func stage_checkpoint(path: String,bytes: PackedByteArray) -> Error:
 var file=FileAccess.open(path,FileAccess.WRITE)
 if file==null:return FileAccess.get_open_error()
 file.store_buffer(bytes)
 file.close()
 return OK if FileAccess.get_file_as_bytes(path)==bytes else ERR_FILE_CORRUPT
static func read_checkpoint(path: String,decode_history: bool=true) -> Dictionary:
 if not FileAccess.file_exists(path):return {"error":"SAVE_NOT_FOUND"}
 var file=FileAccess.open(path,FileAccess.READ)
 if file==null:return {"error":"SAVE_UNREADABLE"}
 var bytes=file.get_buffer(file.get_length())
 file.close()
 var binary=bytes.slice(0,9)=="BG92SAVE\n".to_utf8_buffer()
 var data: Variant
 if binary:
  var body=bytes.slice(73)
  if hash_bytes(body).hex_encode().to_utf8_buffer()!=bytes.slice(9,73):return {"error":"CHECKSUM_MISMATCH"}
  if body.size()<8 or int(body.decode_u64(0))<=0:return {"error":"INVALID_SAVE"}
  var decoded=body.slice(8).decompress(int(body.decode_u64(0)),FileAccess.COMPRESSION_ZSTD)
  if decoded.is_empty():return {"error":"INVALID_SAVE"}
  data=bytes_to_var(decoded)
 else:
  var parser=JSON.new()
  if parser.parse(bytes.get_string_from_utf8())!=OK:return {"error":"INVALID_SAVE"}
  var envelope=parser.data
  if not envelope is Dictionary or not envelope.get("body") is String or not envelope.has("sha256"):return {"error":"INVALID_SAVE"}
  if envelope.body.sha256_text()!=envelope.sha256:return {"error":"CHECKSUM_MISMATCH"}
  if parser.parse(envelope.body)!=OK:return {"error":"INVALID_SAVE"}
  data=parser.data
 if not data is Dictionary or not data.get("state") is Dictionary:return {"error":"INVALID_SAVE"}
 var result=_read_history(path,data,decode_history) if binary and data.has("journal") else {"error":"","data":data}
 if result.error=="":result["bytes"]=bytes
 return result
static func _read_history(path: String,data: Dictionary,decode_history: bool) -> Dictionary:
 var meta=data.journal
 if not meta is Dictionary:return {"error":"INVALID_HISTORY"}
 var history_path=str(meta.get("path",""))
 var expected_path=ProjectSettings.globalize_path(path.trim_suffix(".bak")).simplify_path()+".history."
 if not ProjectSettings.globalize_path(history_path).simplify_path().begins_with(expected_path):return {"error":"INVALID_HISTORY_PATH"}
 var file=FileAccess.open(history_path,FileAccess.READ)
 if file==null:return {"error":"HISTORY_NOT_FOUND"}
 var events=[];var commands=[];var receipts={};var chain="";var offset=int(meta.get("offset",-1))
 if offset<0 or offset>file.get_length():file.close();return {"error":"HISTORY_TRUNCATED"}
 while file.get_position()<offset:
  if offset-file.get_position()<40:file.close();return {"error":"HISTORY_TRUNCATED"}
  var size=int(file.get_64());var digest=file.get_buffer(32)
  if size<8 or size>offset-file.get_position():file.close();return {"error":"HISTORY_TRUNCATED"}
  var payload=file.get_buffer(size)
  if hash_bytes(payload)!=digest:file.close();return {"error":"HISTORY_CHECKSUM_MISMATCH"}
  chain=(chain+digest.hex_encode()).sha256_text()
  if decode_history:
   var raw_size=int(payload.decode_u64(0))
   if raw_size<=0:file.close();return {"error":"INVALID_HISTORY"}
   var unpacked=bytes_to_var(payload.slice(8).decompress(raw_size,FileAccess.COMPRESSION_ZSTD))
   if not unpacked is Dictionary or not unpacked.get("events") is Array or not unpacked.get("command_log") is Array or not unpacked.get("receipts") is Dictionary:file.close();return {"error":"INVALID_HISTORY"}
   events.append_array(unpacked.events);commands.append_array(unpacked.command_log);receipts.merge(unpacked.receipts)
 file.close()
 if chain!=meta.get("chain",""):return {"error":"HISTORY_CHECKSUM_MISMATCH"}
 var cache={"path":history_path,"offset":offset,"chain":chain}
 if not decode_history:return {"error":"","cache":cache}
 if events.size()!=int(meta.get("events",-1)) or commands.size()!=int(meta.get("commands",-1)) or receipts.size()!=int(meta.get("receipts",-1)):return {"error":"HISTORY_CHECKSUM_MISMATCH"}
 var complete={"state":data.state,"spell_history":data.get("spell_history",[]),"events":events,"command_log":commands,"receipts":receipts}
 var keys={}
 for key in receipts:keys[key]=true
 cache.merge({"events":events.size(),"commands":commands.size(),"receipt_keys":keys})
 return {"error":"","data":complete,"cache":cache}
