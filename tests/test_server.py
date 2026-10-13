import pytest
from PIL import Image

from theme_manager import colors, server


@pytest.fixture
def client(tmp_path, monkeypatch):
    monkeypatch.setenv("THEME_MANAGER_WALLPAPERS", str(tmp_path))
    Image.new("RGB", (10, 10), (255, 0, 0)).save(tmp_path / "red.png")
    (tmp_path / "notes.txt").write_text("not an image")
    return server.create_app().test_client()


def test_dominant_color(tmp_path):
    img = tmp_path / "blue.png"
    Image.new("RGB", (10, 10), (0, 0, 255)).save(img)
    assert colors.dominant_color(str(img)) == "#0000ff"


def test_list_only_images(client):
    assert client.get("/api/wallpapers").get_json() == ["red.png"]


def test_serve_wallpaper(client):
    assert client.get("/api/wallpapers/red.png").status_code == 200


def test_apply_rejects_path_traversal(client):
    r = client.post("/api/apply", json={"filename": "../../etc/passwd"})
    assert r.status_code == 400


def test_apply_missing_filename(client):
    assert client.post("/api/apply", json={}).status_code == 400


def test_apply_unknown_file(client):
    assert client.post("/api/apply", json={"filename": "nope.png"}).status_code == 404


def test_apply_rejects_non_image(client):
    assert client.post("/api/apply", json={"filename": "notes.txt"}).status_code == 404
