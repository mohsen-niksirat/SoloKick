"""Two-view face fitting for the default SoloKick rig. No image files on disk."""
import base64
import io
import json
import struct

import numpy as np
from PIL import Image, ImageOps
from scipy.spatial import Delaunay


def photo(encoded):
    try:
        with Image.open(io.BytesIO(base64.b64decode(encoded, validate=True)),
                        formats=["PNG", "JPEG", "WEBP"]) as source:
            if min(source.size) < 96 or source.width * source.height > 4096 * 4096:
                raise ValueError
            image = ImageOps.exif_transpose(source).convert("RGB")
            image.thumbnail((1024, 1024))
            return image
    except (ValueError, OSError, Image.DecompressionBombError) as exc:
        raise ValueError("Use a valid JPEG, PNG or WebP photo (96 px minimum, 16 MP maximum).") from exc


def landmarks(model, image):
    faces = model.process(np.asarray(image)).multi_face_landmarks
    if not faces or len(faces) != 1:
        raise ValueError("Use one visible face in each photo. Try a three-quarter side view.")
    xyz = np.array([(p.x, p.y, p.z) for p in faces[0].landmark]) * [image.width, image.height, image.width]
    # Align each view to the axes through the cheeks and forehead/chin.
    x = xyz[454] - xyz[234]
    y = xyz[10] - xyz[152]
    z = np.cross(x, y)
    axes = np.array([x, np.cross(z, x), z])
    axes /= np.linalg.norm(axes, axis=1, keepdims=True).clip(min=1e-6)
    aligned = (xyz - (xyz[234] + xyz[454]) / 2) @ axes.T
    height = aligned[10, 1] - aligned[152, 1]
    if height < 65:
        raise ValueError("Move closer to the camera.")
    return xyz[:, :2], aligned / height, abs(axes[0, 2])


def build(front, side):
    import mediapipe as mp
    with mp.solutions.face_mesh.FaceMesh(static_image_mode=True, max_num_faces=2) as model:
        pixels, a, front_turn = landmarks(model, front)
        _, b, side_turn = landmarks(model, side)
    if front_turn > 0.34:
        raise ValueError("Look straight at the camera in the first photo.")
    if side_turn < 0.16:
        raise ValueError("Turn your head about 35 degrees for the second photo.")
    low, high = pixels.min(axis=0), pixels.max(axis=0)
    if np.any(low < 0) or np.any(high >= front.size):
        raise ValueError("Keep your whole face inside the frame.")
    # Use frontal proportions for width and height, side landmarks for depth.
    vertices = a.copy()
    vertices[:, 2] = 0.4 * a[:, 2] + 0.6 * b[:, 2]
    vertices[:, 1] -= (a[10, 1] + a[152, 1]) / 2
    vertices[:, 0] *= 0.171 / np.ptp(a[:, 0]).clip(min=0.01)
    vertices[:, 1] *= 0.205
    vertices[:, 2] = np.clip(vertices[:, 2] * 0.19, -0.025, 0.115)
    # Keep the mask outside the rounded stock head, taper its edges into the cheeks.
    vertices[:, 2] = np.maximum(vertices[:, 2], 0.080 - 7 * vertices[:, 0] ** 2 - 3 * vertices[:, 1] ** 2)
    vertices[:, 2] += 0.012
    triangles = Delaunay(vertices[:, :2]).simplices
    left, top = np.floor(low).astype(int)
    right, bottom = np.ceil(high).astype(int)
    uv = (pixels - [left, top]) / [right - left, bottom - top]
    crop = front.crop((left, top, right, bottom)).resize((512, 512), Image.Resampling.LANCZOS)
    jpeg = io.BytesIO()
    crop.save(jpeg, format="JPEG", quality=88)
    cheek = pixels[[50, 280, 205, 425]].astype(int)
    tone = np.median(np.asarray(front)[cheek[:, 1], cheek[:, 0]], axis=0).astype(int)
    # Translate normalized landmark distances to the rig's positive shape weights.
    def weight(value, lo, hi):
        return round(float(np.clip((value - lo) / (hi - lo), 0, 1)), 2)

    def span(i, j):
        return abs(a[i, 0] - a[j, 0])

    shapes = {
        "Jaw_Width": weight(span(172, 397), .48, .77),
        "Eye_Spacing": weight(span(133, 362), .13, .25),
        "Nose_Width": weight(span(98, 327), .14, .26),
        "Mouth_Width": weight(span(61, 291), .23, .38),
        "Chin_Length": weight(abs(a[17, 1] - a[152, 1]), .10, .23),
        "Nose_Length": weight(abs(b[1, 2] - b[168, 2]), .04, .17),
        "Forehead_Height": weight(abs(a[10, 1] - a[9, 1]), .23, .38),
    }
    return glb(vertices, uv, triangles, jpeg.getvalue()), "#%02X%02X%02X" % tuple(tone), shapes


def glb(vertices, uv, triangles, texture):
    binary = bytearray()
    views = []
    for chunk in (vertices.astype("<f4").tobytes(), uv.astype("<f4").tobytes(),
                  triangles.astype("<u2").tobytes(), texture):
        views.append(dict(buffer=0, byteOffset=len(binary), byteLength=len(chunk)))
        binary.extend(chunk)
        binary.extend(bytes(-len(binary) % 4))
    doc = {
        "asset": {"version": "2.0", "generator": "SoloKick"},
        "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}],
        "buffers": [{"byteLength": len(binary)}], "bufferViews": views,
        "accessors": [
            dict(bufferView=0, componentType=5126, type="VEC3", count=len(vertices),
                 min=vertices.min(axis=0).tolist(), max=vertices.max(axis=0).tolist()),
            dict(bufferView=1, componentType=5126, type="VEC2", count=len(uv)),
            dict(bufferView=2, componentType=5123, type="SCALAR", count=triangles.size),
        ],
        "images": [{"bufferView": 3, "mimeType": "image/jpeg"}],
        "textures": [{"source": 0}],
        "materials": [{"doubleSided": True, "pbrMetallicRoughness": {
            "baseColorTexture": {"index": 0}, "metallicFactor": 0, "roughnessFactor": 0.9}}],
        "meshes": [{"primitives": [{"attributes": {"POSITION": 0, "TEXCOORD_0": 1},
                                    "indices": 2, "material": 0}]}],
    }
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    return (struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(binary), len(header), b"JSON")
            + header + struct.pack("<I4s", len(binary), b"BIN\0") + binary)
