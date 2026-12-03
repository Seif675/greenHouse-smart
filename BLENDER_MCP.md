# Relier Claude à Blender (Blender MCP), optionnel

Le jumeau numérique fonctionne déjà sans Blender : la serre est construite en code (Three.js).
Blender sert seulement si tu veux un modèle plus réaliste, exporté en `.glb` et chargé dans la page.

## Installation (Windows)
1. Installer **Blender 3.6+** et **uv** : PowerShell → `powershell -c "irm https://astral.sh/uv/install.ps1 | iex"`
2. Télécharger `addon.py` du projet open source **blender-mcp** (github.com/ahujasid/blender-mcp).
3. Blender → Edit > Preferences > Add-ons > Install… → choisir `addon.py` → cocher « Interface: Blender MCP ».
4. Dans Blender, touche **N** → onglet **BlenderMCP** → **Connect to Claude**.
5. Claude Desktop → Settings > Developer > Edit Config, ajouter :
```json
{ "mcpServers": { "blender": { "command": "uvx", "args": ["blender-mcp"] } } }
```
6. Redémarrer Claude Desktop : un outil « blender » apparaît. Demande par ex. :
   « Crée une serre en verre 16 m × 8 m, 3 planches de culture, un ventilateur sur le pignon est, puis exporte en glb ».

## Ensuite
Mets le fichier dans `web/twin/models/serre.glb` et demande-moi de le charger à la place du modèle en code
(il faut garder des noms d'objets : `pump`, `fan`, `roof`, `lamp`, `bedA`… pour les animations et les clics).

⚠️ Blender MCP exécute du code Python dans Blender : sauvegarde ton fichier .blend avant.
