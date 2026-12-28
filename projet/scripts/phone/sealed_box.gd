extends RefCounted
## Boîte aux lettres chiffrée sur le service de messages : un lieu, une clé et un sceau tirés d'un même secret.
## Sans ce secret, on ne peut ni lire une lettre, ni en fabriquer une fausse.

const Box := preload("res://scripts/phone/sealed_box.gd")
const ROUNDS := 12000                    # rend les essais de numéros au hasard très lents

var topic := ""
var entry := ""                          # laissez-passer tiré du même secret
var _key := PackedByteArray()
var _seal := PackedByteArray()
var _crypto := Crypto.new()


## À partir d'un mot court (numéro d'ami) : long à calculer, exprès.
static func from_word(word: String, use: String) -> Box:
	var h := ("%s|%s|1" % [word, use]).to_utf8_buffer()
	for i in ROUNDS:
		h = sha(h)
	return from_key(h)


## À partir de 32 octets tirés au hasard.
static func from_key(h: PackedByteArray) -> Box:
	var b := Box.new()
	b.topic = sha(h + "lieu".to_utf8_buffer()).hex_encode().left(32)
	b._key = sha(h + "cle".to_utf8_buffer())
	b._seal = sha(h + "sceau".to_utf8_buffer())
	b.entry = sha(h + "entree".to_utf8_buffer()).hex_encode().left(24)
	return b


static func sha(b: PackedByteArray) -> PackedByteArray:
	var c := HashingContext.new()
	c.start(HashingContext.HASH_SHA256)
	c.update(b)
	return c.finish()


func seal(d: Dictionary) -> String:
	var body := JSON.stringify(d).to_utf8_buffer()
	var pad := 16 - body.size() % 16
	for i in pad:
		body.append(pad)
	var iv := _crypto.generate_random_bytes(16)
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, _key, iv)
	var out := iv + aes.update(body)
	aes.finish()
	return Marshalls.raw_to_base64(out + _crypto.hmac_digest(HashingContext.HASH_SHA256, _seal, out).slice(0, 16))


## Vide si la lettre est abîmée, ou écrite par quelqu'un qui n'a pas le secret.
func open(text: String) -> Dictionary:
	var raw := Marshalls.base64_to_raw(text)
	if raw.size() < 48 or (raw.size() - 32) % 16 != 0:
		return {}
	var body := raw.slice(0, raw.size() - 16)
	if not _crypto.constant_time_compare(_crypto.hmac_digest(HashingContext.HASH_SHA256, _seal, body).slice(0, 16), raw.slice(raw.size() - 16)):
		return {}
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, _key, body.slice(0, 16))
	var plain := aes.update(body.slice(16))
	aes.finish()
	var pad := plain[-1]
	if pad < 1 or pad > 16:
		return {}
	var out: Variant = JSON.parse_string(plain.slice(0, plain.size() - pad).get_string_from_utf8())
	return out if out is Dictionary else {}
