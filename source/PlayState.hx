package;

import flixel.FlxG;
import flixel.FlxState;
import koalaty.Scene as KScene;

class PlayState extends FlxState {
	var scene:KScene;

	override public function create():Void {
		super.create();
		trace("aaaand, now!!!!!!!!!!!!!!!!!!!");

		// Create the scene
		scene = new KScene(FlxG.width, FlxG.height);
		add(scene);
		
	}

	override public function update(elapsed:Float):Void {
		super.update(elapsed);
		
	}
}
