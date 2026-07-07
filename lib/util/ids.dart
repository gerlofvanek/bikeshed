/// SMSG ids open with a big-endian timestamp, so the tail is what tells two apart.
String shortId(String id) =>
    id.length <= 8 ? id : id.substring(id.length - 8);
