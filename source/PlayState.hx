package;

import flixel.FlxG;
import flixel.FlxState;
import foxlite.FoxScene;
import foxlite.FoxCamera;
import foxlite.FoxModel;
import foxlite.mesh.FoxCubeMesh;
import foxlite.material.FoxMaterial;
import foxlite.texture.FoxTexture;
import foxlite.renderer.FoxRenderer;

class PlayState extends FlxState {
	var scene:FoxScene;
	var cam:FoxCamera;
	var model:FoxModel;

	override public function create():Void {
		super.create();

		// Create the scene
		scene = new FoxScene(FlxG.width, FlxG.height);
		add(scene);

		// Create the camera
		// Set the camara on z = 5 seening to -Z 
		cam = new FoxCamera(0, 0, 5);
		cam.fov = 60;
		cam.near = 0.05;
		cam.far = 1000;
		scene.foxCameras.push(cam);
		scene.add(cam);

		// Create a texture
		var rutaImagen:String = "assets/foxlite.png";
		var tex:FoxTexture = FoxTexture.fromImageRaw(rutaImagen);

		if (tex == null) {
			trace("[PlayState] Texture not found: " + rutaImagen);
			// fallback: use missing texture
			tex = FoxRenderer.MISSING_TEXTURE;
		} else {
			trace("[PlayState] Texture loaded: " + rutaImagen);
		}

		// Make material
		var mat = FoxMaterial.createBasic();
		mat.textures.set("bitmap", tex); // use "bitmap" as texture name for the base shader

		// Cube
		var cubeMesh = new FoxCubeMesh(2, 2, 2, mat);
		model = new FoxModel(0, 0, 0);
		model.addMesh(cubeMesh);
		scene.add(model);
	}

	override public function update(elapsed:Float):Void {
		super.update(elapsed);
		// Rotate the model
		model.rotation.y += 0.02;
	}
}