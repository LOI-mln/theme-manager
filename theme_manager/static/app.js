async function loadWallpapers() {
    try {
        const response = await fetch('/api/wallpapers');
        const wallpapers = await response.json();

        const gallery = document.getElementById('gallery');
        gallery.replaceChildren();

        wallpapers.forEach(wp => {
            const card = document.createElement('div');
            card.className = 'card';
            card.onclick = () => applyTheme(wp);

            const wrapper = document.createElement('div');
            wrapper.className = 'card-img-wrapper';
            const img = document.createElement('img');
            img.className = 'card-img';
            img.src = '/api/wallpapers/' + encodeURIComponent(wp);
            img.alt = wp;
            img.loading = 'lazy';
            wrapper.appendChild(img);

            const info = document.createElement('div');
            info.className = 'card-info';
            const title = document.createElement('span');
            title.className = 'card-title';
            title.textContent = wp;
            const tag = document.createElement('span');
            tag.className = 'apply-tag';
            tag.textContent = 'Appliquer';
            info.append(title, tag);

            card.append(wrapper, info);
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
