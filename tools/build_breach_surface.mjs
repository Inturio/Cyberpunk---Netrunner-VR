import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const [templateDirectory, outputDirectory] = process.argv.slice(2);
if (!templateDirectory || !outputDirectory) {
    throw new Error("Usage: node build_breach_surface.mjs <vrport/ui template directory> <output directory>");
}

const backingDirectory = String.raw`netrunnervr\breach`;
const widgetPath = String.raw`vrport\ui\vr_menu.inkwidget`;
const backingId = 2482346998624055297n;

function read(name) {
    return JSON.parse(readFileSync(join(templateDirectory, name), "utf8"));
}

function write(document, name) {
    document.Header.ArchiveFileName = `netrunnervr/breach/${name}`;
    writeFileSync(join(outputDirectory, `${name}.json`), JSON.stringify(document, null, 2) + "\n");
}

const entity = read("vr_menu.ent.json");
const entityRoot = entity.Data.RootChunk;
const widget = entityRoot.components.find(component => component.name?.$value === "vrp_menu_ui");
if (widget?.widgetResource?.DepotPath?.$value !== widgetPath) {
    throw new Error("Expected the VR port world widget and its original render target.");
}

const display = entityRoot.components.find(component =>
    component.$type === "entMeshComponent" && component.name?.$value === "display");
if (!display?.mesh?.DepotPath) {
    throw new Error("Expected the bound display mesh.");
}

function resource(path) {
    return { DepotPath: { $type: "ResourcePath", $storage: "string", $value: path }, Flags: "Default" };
}

const pkg = entityRoot.compiledData.Data;
function addBacking(name, id) {
    const backing = structuredClone(display);
    const path = `${backingDirectory}\\${name}.mesh`;
    backing.id = String(id);
    backing.name.$value = name;
    backing.mesh = resource(path);
    backing.isEnabled = 0;
    // Both meshes are in local XY. Local +Z points toward the player.
    backing.localTransform.Position.z.Bits = Math.round(-0.003 * 131072);
    // Keep the backing inside the visible portion of the 1 x 0.5 metre world canvas.
    backing.visualScale.X = 0.458;
    backing.visualScale.Y = 0.308;
    pkg.CruidDict[String(pkg.Chunks.length)] = backing.id;
    pkg.Chunks.push(structuredClone(backing));
    entityRoot.components.push(backing);
    entityRoot.resolvedDependencies.push(resource(path));
}

addBacking("backing", backingId);

const mesh = read("vr_menu_plane.mesh.json");
const meshRoot = mesh.Data.RootChunk;
const material = meshRoot.preloadLocalMaterialInstances.find(entry =>
    entry.Data?.baseMaterial?.DepotPath?.$value === String.raw`base\fx\shaders\parallaxscreen_transparent_ui.mt`);
if (!material) {
    throw new Error("Expected the source material slot on the flat mesh.");
}
const white = resource(String.raw`engine\textures\editor\white.xbm`);
material.Data.baseMaterial = resource(String.raw`engine\materials\metal_base.remt`);
material.Data.values = [
    { $type: "rRef:ITexture", BaseColor: white },
    { $type: "Vector4", BaseColorScale: { $type: "Vector4", X: 0.009, Y: 0.005, Z: 0.008, W: 1.0 } },
    { $type: "rRef:ITexture", Metalness: white },
    { $type: "Float", MetalnessScale: 0.0 },
    { $type: "rRef:ITexture", Roughness: white },
    { $type: "Float", RoughnessScale: 1.0 },
];
meshRoot.parameters = [];

mkdirSync(outputDirectory, { recursive: true });
write(mesh, "backing.mesh");

const glass = read("vr_menu_glass_plane.mesh.json");
const glassRoot = glass.Data.RootChunk;
const glassMaterial = glassRoot.preloadLocalMaterialInstances.find(entry =>
    entry.Data?.baseMaterial?.DepotPath?.$value === String.raw`base\materials\glass_onesided.mt`);
const glassOpacity = glassMaterial?.Data.values.find(entry => "Opacity" in entry);
const glassTint = glassMaterial?.Data.values.find(entry => "TintColor" in entry);
const glassBlur = glassMaterial?.Data.values.find(entry => "BlurRadius" in entry);
if (!glassOpacity || !glassTint || !glassBlur) {
    throw new Error("Expected tint, opacity and blur on the world menu's glass material.");
}
glassRoot.parameters = [];
Object.assign(glassTint.TintColor, { Red: 0, Green: 0, Blue: 0 });
glassBlur.BlurRadius = 0;

// Toggle one backing at a time. Zero opacity disables all backings.
for (let level = 1; level < 10; level++) {
    const name = `backing_${level}`;
    addBacking(name, backingId + BigInt(level));
    glassOpacity.Opacity = level / 10;
    write(glass, `${name}.mesh`);
}

write(entity, "surface.ent");
