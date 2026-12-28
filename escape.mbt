///|
fn nibble(b : Byte) -> Int32 raise {
  let n = b.to_int()
  if n >= 48 && n <= 57 {
    return n - 48
  }
  if n >= 65 && n <= 70 {
    return n - 55
  }
  if n >= 97 && n <= 102 {
    return n - 87
  }
  fail("invalid hexadecimal escape")
}

///|
fn decoded_kind(value : StringView, universal : Bool) -> StringView raise {
  if value.contains("\\") {
    decode_field(value, universal)[:]
  } else {
    value
  }
}

///|
/// Field values use the traditional tab, CR, LF and backslash escapes.
/// u-ctags adds control characters and hex bytes. Ex addresses use different
/// quoting rules and are deliberately never passed here.
fn decode_field(field : StringView, universal : Bool) -> String raise {
  if !field.contains("\\") {
    return field.to_owned()
  }
  let bytes = @utf8.encode(field)
  let output : Array[Byte] = []
  let mut i = 0
  while i < bytes.length() {
    let b = bytes[i]
    i += 1
    if b != b'\\' || i == bytes.length() {
      output.push(b)
      continue
    }
    let code = bytes[i]
    i += 1
    match code {
      b'x' if universal => {
        guard i + 1 < bytes.length() else {
          fail("truncated hexadecimal escape")
        }
        let byte = (nibble(bytes[i]) * 16 + nibble(bytes[i + 1])).to_byte()
        guard byte != 0 else { fail("unexpected NUL escape") }
        output.push(byte)
        i += 2
      }
      b't' => output.push(b'\t')
      b'n' => output.push(b'\n')
      b'r' => output.push(b'\r')
      b'a' if universal => output.push(7)
      b'b' if universal => output.push(8)
      b'v' if universal => output.push(11)
      b'f' if universal => output.push(12)
      b'\\' => output.push(b'\\')
      _ => {
        output.push(b)
        output.push(code)
      }
    }
  }
  @utf8.decode(Bytes::from_array(output), ignore_bom=false)
}
