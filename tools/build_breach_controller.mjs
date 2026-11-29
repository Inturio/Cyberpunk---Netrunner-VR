import { readFileSync, writeFileSync } from "node:fs";

const [worldSurfaceTemplate, output] = process.argv.slice(2);
if (!worldSurfaceTemplate || !output) {
    throw new Error("Usage: node build_breach_controller.mjs <vr_menu.ent.json> <controller.ent.json>");
}

const entity = JSON.parse(readFileSync(worldSurfaceTemplate, "utf8"));
const root = entity.Data.RootChunk;
const resource = String.raw`base\gameplay\gui\fullscreen\hacking_minigame\hacking_minigame.inkwidget`;
const depotPath = { $type: "ResourcePath", $storage: "string", $value: resource };
const rootItem = { $type: "CName", $storage: "string", $value: "Root" };

for (const components of [root.components, root.compiledData.Data.Chunks]) {
    const display = components.find(({ $type, name }) => $type === "entMeshComponent" && name?.$value === "display");
    const widget = components.find(({ $type }) => $type === "WorldWidgetComponent");
    if (!display || !widget) {
        throw new Error("The VR port surface must contain its bound display and WorldWidgetComponent.");
    }
    // The stock world component starts its controller only when its bound mesh is active.
    // Keep the mount sub-millimetric. The separately spawned Kiroshi mesh supplies the visible surface.
    display.isEnabled = 1;
    display.visualScale = { $type: "Vector3", X: 0.0008, Y: 0.0008, Z: 0.0008 };
    widget.itemNameToSpawn = rootItem;
    widget.widgetResource.DepotPath = depotPath;
}

root.resolvedDependencies.push({ DepotPath: depotPath, Flags: "Default" });
entity.Header.ArchiveFileName = "netrunnervr/breach/controller.ent";
writeFileSync(output, JSON.stringify(entity, null, 2) + "\n");
