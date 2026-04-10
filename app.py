import os
import subprocess
import threading
import webview
from flask import Flask, jsonify, request, send_from_directory, render_template_string

app = Flask(__name__)
HERE = os.path.dirname(os.path.abspath(__file__))
WALLPAPERS_DIR = os.path.expanduser(os.environ.get("THEME_MANAGER_WALLPAPERS", "~/Wallpapers"))
THEME_SCRIPT = os.path.join(HERE, "theme.sh")
SET_WALLPAPER_SCRIPT = os.path.join(HERE, "set_wallpaper_all_spaces.py")

HTML_TEMPLATE = """
<!DOCTYPE html>
<html lang="fr">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Theme Manager</title>
    <link href="https://fonts.googleapis.com/css2?family=Inter:wght@300;400;500;600&display=swap" rel="stylesheet">
    <style>
        :root {
            --bg: #09090b;
            --text: #f4f4f5;
            --text-muted: #71717a;
            --card-bg: #18181b;
            --card-border: #27272a;
            --card-border-hover: #3f3f46;
            --accent: #3b82f6;
            --toast-success: #10b981;
            --toast-error: #ef4444;
        }
        * {
            box-sizing: border-box;
            margin: 0;
            padding: 0;
        }
        body {
            font-family: 'Inter', -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
            background-color: var(--bg);
            color: var(--text);
            padding: 50px 30px;
            display: flex;
            flex-direction: column;
            align-items: center;
            min-height: 100vh;
            overflow-y: auto;
            -webkit-font-smoothing: antialiased;
        }
        .container {
            width: 100%;
            max-width: 1100px;
            display: flex;
            flex-direction: column;
        }
        header {
            border-bottom: 1px solid var(--card-border);
            padding-bottom: 30px;
            margin-bottom: 45px;
            display: flex;
            flex-direction: column;
            align-items: center;
            width: 100%;
        }
        .app-title {
            font-size: 1.15rem;
            font-weight: 500;
            letter-spacing: 0.25em;
            color: var(--text);
            margin-bottom: 8px;
            text-transform: uppercase;
            text-align: center;
        }
        .app-subtitle {
            font-size: 0.85rem;
            font-weight: 400;
            color: var(--text-muted);
            text-align: center;
        }
        .gallery {
            display: grid;
            grid-template-columns: repeat(auto-fill, minmax(260px, 1fr));
            gap: 24px;
            width: 100%;
        }
        .card {
            position: relative;
            background: var(--card-bg);
            border: 1px solid var(--card-border);
            border-radius: 8px;
            overflow: hidden;
            cursor: pointer;
            aspect-ratio: 16/10;
            transition: all 0.25s cubic-bezier(0.16, 1, 0.3, 1);
        }
        .card:hover {
            transform: translateY(-2px);
            border-color: var(--card-border-hover);
            box-shadow: 0 12px 24px -10px rgba(0, 0, 0, 0.6);
        }
        .card-img-wrapper {
            width: 100%;
            height: 100%;
            overflow: hidden;
            position: relative;
        }
        .card-img {
            width: 100%;
            height: 100%;
            object-fit: cover;
            transition: transform 0.4s cubic-bezier(0.16, 1, 0.3, 1);
        }
        .card:hover .card-img {
            transform: scale(1.03);
        }
        .card-info {
            position: absolute;
            bottom: 0;
            left: 0;
            right: 0;
            padding: 12px 16px;
            background: rgba(24, 24, 27, 0.85);
            backdrop-filter: blur(12px);
            -webkit-backdrop-filter: blur(12px);
            border-top: 1px solid rgba(255, 255, 255, 0.04);
            display: flex;
            justify-content: space-between;
            align-items: center;
            z-index: 10;
        }
        .card-title {
            font-size: 0.8rem;
            font-weight: 450;
            color: var(--text);
            white-space: nowrap;
            overflow: hidden;
            text-overflow: ellipsis;
            max-width: 70%;
        }
        .apply-tag {
            font-size: 0.68rem;
            font-weight: 600;
            text-transform: uppercase;
            letter-spacing: 0.05em;
            color: var(--text-muted);
            border: 1px solid var(--card-border);
            padding: 4px 8px;
            border-radius: 4px;
            background: transparent;
            transition: all 0.25s cubic-bezier(0.16, 1, 0.3, 1);
        }
        .card:hover .apply-tag {
            color: #ffffff;
            background: var(--accent);
            border-color: var(--accent);
        }
        
        /* Loading Overlay */
        .loader-overlay {
            position: fixed;
            top: 0;
            left: 0;
            width: 100%;
            height: 100%;
            background: rgba(9, 9, 11, 0.85);
            backdrop-filter: blur(20px);
            -webkit-backdrop-filter: blur(20px);
            display: flex;
            flex-direction: column;
            justify-content: center;
            align-items: center;
            z-index: 1000;
            opacity: 0;
            pointer-events: none;
            transition: opacity 0.3s cubic-bezier(0.16, 1, 0.3, 1);
        }
        .loader-overlay.active {
            opacity: 1;
            pointer-events: all;
        }
        .loader-label {
            font-size: 0.72rem;
            font-weight: 500;
            text-transform: uppercase;
            letter-spacing: 0.2em;
            color: var(--text-muted);
            margin-bottom: 12px;
        }
        .progress-bar-container {
            width: 180px;
            height: 2px;
            background: rgba(255, 255, 255, 0.08);
            border-radius: 1px;
            overflow: hidden;
            position: relative;
        }
        .progress-bar-fill {
            height: 100%;
            width: 40%;
            background: var(--accent);
            border-radius: 1px;
            position: absolute;
            animation: progress-move 1.4s infinite linear;
        }
        @keyframes progress-move {
            0% { transform: translateX(-100%); }
            100% { transform: translateX(250%); }
        }
        
        /* Toast Notification */
        .toast {
            position: fixed;
            bottom: 30px;
            right: 30px;
            transform: translateY(100px);
            background: #18181b;
            border: 1px solid var(--card-border);
            border-left: 3px solid var(--toast-success);
            color: var(--text);
            padding: 12px 20px;
            border-radius: 6px;
            font-size: 0.85rem;
            font-weight: 450;
            box-shadow: 0 10px 30px -5px rgba(0, 0, 0, 0.5);
            transition: all 0.35s cubic-bezier(0.16, 1, 0.3, 1);
            z-index: 1001;
            display: flex;
            align-items: center;
            opacity: 0;
            pointer-events: none;
        }
        .toast.show {
            transform: translateY(0);
            opacity: 1;
            pointer-events: all;
        }
        .toast.error {
            border-left-color: var(--toast-error);
        }
    </style>
</head>
<body>
    <div class="container">
        <header>
            <h1 class="app-title">Theme Manager</h1>
            <p class="app-subtitle">Gestionnaire de thèmes sketchybar, kitty et borders</p>
        </header>
        
        <div class="gallery" id="gallery">
            <!-- Wallpapers loaded dynamically -->
        </div>
    </div>

    <div class="loader-overlay" id="loader">
        <div class="loader-label">Application du thème</div>
        <div class="progress-bar-container">
            <div class="progress-bar-fill"></div>
        </div>
    </div>

    <div class="toast" id="toast">Thème appliqué avec succès ! ✨</div>

    <script>
        async function loadWallpapers() {
            try {
                const response = await fetch('/api/wallpapers');
                const wallpapers = await response.json();
                
                const gallery = document.getElementById('gallery');
                gallery.innerHTML = '';
                
                wallpapers.forEach(wp => {
                    const card = document.createElement('div');
                    card.className = 'card';
                    card.onclick = () => applyTheme(wp);
                    
                    card.innerHTML = `
                        <div class="card-img-wrapper">
                            <img src="/api/wallpapers/${wp}" class="card-img" alt="${wp}" loading="lazy">
                        </div>
                        <div class="card-info">
                            <span class="card-title">${wp}</span>
                            <span class="apply-tag">Appliquer</span>
                        </div>
                    `;
                    gallery.appendChild(card);
                });
            } catch (error) {
                console.error("Erreur de chargement des fonds d'écran", error);
                showToast("Erreur de chargement des fonds d'écran", true);
            }
        }

        async function applyTheme(filename) {
            const loader = document.getElementById('loader');
            loader.classList.add('active');
            
            try {
                const response = await fetch('/api/apply', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ filename })
                });
                
                const result = await response.json();
                
                if (result.success) {
                    showToast("Thème appliqué avec succès ! ✨");
                } else {
                    showToast("Erreur: " + result.error, true);
                }
            } catch (error) {
                showToast("Erreur de connexion au serveur", true);
            } finally {
                loader.classList.remove('active');
            }
        }

        function showToast(message, isError = false) {
            const toast = document.getElementById('toast');
            toast.textContent = message;
            
            if (isError) {
                toast.classList.add('error');
            } else {
                toast.classList.remove('error');
            }
            
            toast.classList.add('show');
            
            setTimeout(() => {
                toast.classList.remove('show');
            }, 3000);
        }

        // Initialize
        loadWallpapers();
    </script>
</body>
</html>
"""

@app.route('/')
def index():
    return render_template_string(HTML_TEMPLATE)

@app.route('/api/wallpapers')
def get_wallpapers():
    if not os.path.exists(WALLPAPERS_DIR):
        os.makedirs(WALLPAPERS_DIR)
    
    files = [f for f in os.listdir(WALLPAPERS_DIR) if f.lower().endswith(('.png', '.jpg', '.jpeg', '.webp'))]
    return jsonify(sorted(files))

@app.route('/api/wallpapers/<filename>')
def serve_wallpaper(filename):
    return send_from_directory(WALLPAPERS_DIR, filename)

@app.route('/api/apply', methods=['POST'])
def apply_theme():
    data = request.json
    filename = data.get('filename')
    
    if not filename:
        return jsonify({'success': False, 'error': 'Filename missing'}), 400
        
    filepath = os.path.join(WALLPAPERS_DIR, filename)
    
    if not os.path.exists(filepath):
        return jsonify({'success': False, 'error': 'File not found'}), 404
    
    # Full PATH so subprocess can find matugen, sketchybar, etc.
    env = os.environ.copy()
    env['PATH'] = '/opt/homebrew/bin:/usr/local/bin:' + os.path.expanduser('~/.cargo/bin') + ':' + env.get('PATH', '')
    env['PYTHONPATH'] = os.path.expanduser('~/Library/Python/3.9/lib/python/site-packages') + ':' + env.get('PYTHONPATH', '')
        
    try:
        # 1. Set wallpaper on ALL screens and ALL desktops/Spaces
        #    Uses a Python script that directly patches the macOS wallpaper plist
        #    for every Space, then restarts WallpaperAgent to apply.
        subprocess.run(["/usr/bin/python3", SET_WALLPAPER_SCRIPT, filepath], check=True, env=env)
        
        # 2. Extract dominant color via native python3 subprocess
        #    (app may run under Rosetta x86_64 but PIL is arm64, so we call native python3)
        color_script = f"""
import sys
sys.path.insert(0, '{os.path.expanduser("~/Library/Python/3.9/lib/python/site-packages")}')
from PIL import Image
img = Image.open('{filepath}').convert('RGB')
img.thumbnail((50, 50))
pixels = list(img.getdata())
r = sum(p[0] for p in pixels) // len(pixels)
g = sum(p[1] for p in pixels) // len(pixels)
b = sum(p[2] for p in pixels) // len(pixels)
print(f'#{{r:02x}}{{g:02x}}{{b:02x}}')
"""
        color_proc = subprocess.run(
            ['arch', '-arm64', '/usr/bin/python3', '-c', color_script],
            capture_output=True, text=True
        )
        
        if color_proc.returncode != 0 or not color_proc.stdout.strip():
            return jsonify({
                'success': False,
                'error': f'Color extraction failed: {color_proc.stderr}'
            }), 500
        
        color = color_proc.stdout.strip()
        
        # 3. Run the theme.sh script with wallpaper path AND pre-extracted color
        process = subprocess.run(
            ['bash', THEME_SCRIPT, filepath, color], 
            capture_output=True, 
            text=True,
            env=env
        )
        
        if process.returncode != 0:
            combined = (process.stdout + '\n' + process.stderr).strip()
            return jsonify({
                'success': False, 
                'error': f'Theme script failed: {combined}'
            }), 500
            
        return jsonify({'success': True})
        
    except Exception as e:
        return jsonify({'success': False, 'error': str(e)}), 500

def start_flask():
    app.run(host='127.0.0.1', port=5051, debug=False, use_reloader=False)

if __name__ == '__main__':
    t = threading.Thread(target=start_flask)
    t.daemon = True
    t.start()
    
    webview.create_window('Theme Manager', 'http://127.0.0.1:5051', width=1050, height=800, background_color='#09090b', text_select=False)
    webview.start()
