import os
from PIL import Image


def test_macos_assets():
    dark_wp = "assets/wallpapers/macOS-Dark.jpg"
    light_wp = "assets/wallpapers/macOS-Light.jpg"
    assert os.path.isfile(dark_wp), "Dark wallpaper missing"
    assert os.path.isfile(light_wp), "Light wallpaper missing"

    assert not os.path.exists("assets/wallpapers/macOS-Tahoe-Dark.jpg"), "Old Tahoe dark wallpaper still present"
    assert not os.path.exists("assets/wallpapers/macOS-Tahoe-Light.jpg"), "Old Tahoe light wallpaper still present"
    assert not os.path.exists("wallpapers/macOS-Tahoe-Dark.jpg"), "Old Tahoe dark wallpaper still present in wallpapers/"
    assert not os.path.exists("wallpapers/macOS-Tahoe-Light.jpg"), "Old Tahoe light wallpaper still present in wallpapers/"

    with Image.open(dark_wp) as im:
        assert im.width >= 2560 and im.height >= 1440
    with Image.open(light_wp) as im:
        assert im.width >= 2560 and im.height >= 1440

    assert os.path.isfile("assets/themes/macOS-Dark/gtk-3.0/gtk.css")
    assert os.path.isfile("assets/themes/macOS-Light/gtk-3.0/gtk.css")
    assert os.path.isfile("assets/icons/stage-manager.svg")
    print("All macOS assets verified!")


if __name__ == "__main__":
    test_macos_assets()
