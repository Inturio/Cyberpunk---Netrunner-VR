"""Build the companion's small, emissive socket bezel with the local WolvenKit CLI."""

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def write(path, document):
    document["Header"]["ArchiveFileName"] = ""
    path.write_text(json.dumps(document), encoding="utf-8")


def name(value):
    return {"$type": "CName", "$storage": "string", "$value": value}


def resource(value):
    return {"$type": "ResourcePath", "$storage": "string", "$value": value}


def chamfer(x, y, cut, z):
    return [(-x + cut, -y, z), (x - cut, -y, z), (x, -y + cut, z), (x, y - cut, z),
            (x - cut, y, z), (-x + cut, y, z), (-x, y - cut, z), (-x, -y + cut, z)]


def make_geometry(builder, output):
    # A cyan lip over a matte surround. Both leave the physical aperture open.
    inner = chamfer(0.0051, 0.0054, 0.0009, 0.0012)
    edge = chamfer(0.0082, 0.0085, 0.0018, 0.0014)
    foot = chamfer(0.012, 0.0117, 0.0032, 0.0)
    for material, outer, opening in (("backing", foot, edge), ("shimmer", edge, inner)):
        for index, point in enumerate(outer):
            next_index = (index + 1) % len(outer)
            vertices = [point, outer[next_index], opening[next_index], opening[index]]
            uv = [(x / 0.024 + 0.5, y / 0.024 + 0.5) for x, y, _ in vertices]
            builder.quad(material, *vertices, uv=uv)
    builder.write(output, "socket_bezel")


def matte_material(material):
    root = material["Data"]["RootChunk"]
    root["baseMaterial"]["DepotPath"] = resource("engine\\materials\\metal_base.remt")
    white = {"DepotPath": resource("engine\\textures\\editor\\white.xbm"), "Flags": "Default"}
    root["values"] = [
        {"$type": "rRef:ITexture", "BaseColor": white},
        {"$type": "Vector4", "BaseColorScale": {"$type": "Vector4", "X": 0.015, "Y": 0.032, "Z": 0.046, "W": 1.0}},
        {"$type": "rRef:ITexture", "Metalness": white},
        {"$type": "Float", "MetalnessScale": 0.0},
        {"$type": "rRef:ITexture", "Roughness": white},
        {"$type": "Float", "RoughnessScale": 1.0},
    ]
    return material


def build(cli, port, output, temp_dir):
    sys.path.insert(0, str(port / "tools/vr_lobby_assets"))
    from gltf import Builder

    raw = port / "mods/archive/source/raw/vrport"
    depot = "netrunnervr\\socket\\"
    output.mkdir(parents=True, exist_ok=True)

    def run(*args, import_mesh=False):
        result = subprocess.run([str(cli), *map(str, args)], capture_output=True, text=True,
                                encoding="utf-8", errors="replace")
        if result.returncode and not (import_mesh and "Imported 1/1 file(s)" in result.stdout):
            raise RuntimeError(result.stdout + result.stderr)
        return result.stdout

    with tempfile.TemporaryDirectory(prefix="nrv-socket-", dir=temp_dir) as scratch:
        work = Path(scratch)
        pack = work / "zz_NetrunnerVR_SocketGlow"
        target = pack / "netrunnervr/socket"
        target.mkdir(parents=True)

        template = read(raw / "ui/vr_lobby_plane.mesh.json")
        write(work / "socket_bezel.mesh.json", template)
        run("convert", "deserialize", work / "socket_bezel.mesh.json", "-o", work)
        make_geometry(Builder(), work / "socket_bezel.glb")
        imported = run("import", work, "-o", work, "-k", import_mesh=True)
        if "Imported 1/1 file(s)" not in imported:
            raise RuntimeError(imported)
        run("convert", "serialize", work / "socket_bezel.mesh", "-o", work)
        mesh = read(work / "socket_bezel.mesh.json")
        root = mesh["Data"]["RootChunk"]
        if len(root["renderResourceBlob"]["Data"]["header"]["renderChunkInfos"]) != 2:
            raise RuntimeError("Expected backing and shimmer mesh chunks")
        appearances = [("search", 0.22), ("capture", 0.44)]
        materials = ["backing", *(label for label, _ in appearances)]
        root["appearances"] = [{"HandleId": str(9000 + i), "Data": {
            "$type": "meshMeshAppearance", "name": name(label), "tags": [], "chunkMaterials": [name("backing"), name(label)]}}
            for i, (label, _) in enumerate(appearances)]
        root["materialEntries"] = [{"$type": "CMeshMaterialEntry", "index": i, "isLocalInstance": 0,
                                    "name": name(label)} for i, label in enumerate(materials)]
        root["externalMaterials"] = [{"DepotPath": resource(depot + label + ".mi"), "Flags": "Default"}
                                     for label in materials]
        root["preloadExternalMaterials"] = []
        root["preloadLocalMaterialInstances"] = []
        root["localMaterialInstances"] = []
        root["localMaterialBuffer"] = {"$type": "meshMeshMaterialBuffer", "materials": [],
                                       "rawData": None, "rawDataHeaders": []}
        root["forceLoadAllAppearances"] = 1
        write(work / "socket_bezel.mesh.json", mesh)

        for label, brightness in appearances:
            material = read(raw / "reload_glow/glow_pulse.mi.json")
            values = material["Data"]["RootChunk"]["values"]
            for entry in values:
                if "HighlightIntensity" in entry:
                    entry["HighlightIntensity"] = brightness
                if "HighlightColor" in entry:
                    entry["HighlightColor"].update(Red=56, Green=219, Blue=255)
            write(work / (label + ".mi.json"), material)
        write(work / "backing.mi.json", matte_material(read(raw / "reload_glow/glow_pulse.mi.json")))

        entity = read(raw / "ui/vr_marker.ent.json")
        root = entity["Data"]["RootChunk"]
        component = next(c for c in root["components"] if c["$type"] == "entMeshComponent")
        component["name"] = name("socket_bezel")
        component["mesh"]["DepotPath"] = resource(depot + "socket_bezel.mesh")
        component["meshAppearance"] = name("search")
        component["chunkMask"] = "3"
        component["renderingPlane"] = "RPl_Scene"
        # The exporter stores both expanded components and a compiled entity package.
        # Keep the matching ID in both so the game cannot instantiate the template's widget.
        package = root["compiledData"]["Data"]
        package["Chunks"] = [package["Chunks"][0], component]
        package["CruidDict"] = {"0": "0", "1": component["id"]}
        root["inplaceResources"] = []
        root["resolvedDependencies"] = [{"DepotPath": resource(depot + "socket_bezel.mesh"), "Flags": "Default"}]
        root["components"] = [component]
        write(work / "socket_bezel.ent.json", entity)

        for path in ("socket_bezel.mesh.json", "socket_bezel.ent.json", "backing.mi.json", "search.mi.json", "capture.mi.json"):
            run("convert", "deserialize", work / path, "-o", target)
        if len(list(target.iterdir())) != 5:
            raise RuntimeError("Incomplete socket archive inputs")
        run("pack", "-p", pack, "-o", output)
        archive = output / (pack.name + ".archive")
        if not archive.exists() or archive.stat().st_size == 0:
            raise RuntimeError("WolvenKit did not produce the socket archive")
        print(archive)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", required=True, type=Path)
    parser.add_argument("--port", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--temp-dir", type=Path)
    args = parser.parse_args()
    build(args.cli.resolve(), args.port.resolve(), args.output.resolve(), args.temp_dir)
