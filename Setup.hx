package;

import haxe.xml.Parser;
import haxe.crypto.Sha256;
import haxe.xml.Access;
import haxe.Json;
import sys.io.File;
import sys.io.Process;
import sys.FileSystem;
import haxe.iterators.ArrayIterator;
import StringBuf;

using StringTools;
class Setup {

	private static function recursiveDelete(path:String) {
		for(file in FileSystem.readDirectory(path)) {
			var p = '$path/$file';
			if(FileSystem.isDirectory(p))
				recursiveDelete(p);
			else
				FileSystem.deleteFile(p);
		}
		FileSystem.deleteDirectory(path);
	}
	
	public static function addMissingFolders(path:String):String {
		#if sys
		var folders:Array<String> = path.split("/");
		var currentPath:String = "";

		for (folder in folders) {
			currentPath += folder + "/";
			if (!FileSystem.exists(currentPath))
				FileSystem.createDirectory(currentPath);
		}
		#end
		return path;
	}

	public static function prettyPrint(text:String) {
		final lines = text.split("\n");
		var length = -1;
		for(line in lines)
			if(line.length > length)
				length = line.length;
		var header = "══════";
		for(i in 0...length)
			header += "═";
		Sys.println("");
		Sys.println('╔$header╗');
		for(line in lines) {
			Sys.println('║   ${centerText(line, length)}   ║');
		}
		Sys.println('╚$header╝');
	}
	public static function centerText(text:String, width:Int):String {
		final centerOffset = (width - text.length) / 2;
		final left = repeat(' ', Math.floor(centerOffset));
		final right = repeat(' ', Math.ceil(centerOffset));
		return left + text + right;
	}

	public static inline function repeat(ch:String, amt:Int) {
		var str = "";
		for(i in 0...amt)
			str += ch;
		return str;
	}

	public static function main() {
		var args = Sys.args();
		var libFile = "./building/libs.xml";

		/*if(args.existsOption("lib")) {
			libFile = args.getOption("lib");
			if(libFile == null) {
				Sys.println('Please specify a file with the --lib option as --lib=path/to/libs.xml');
				return;
			}
		}*/

		if(!FileSystem.exists(libFile)) {
			Sys.println('File $libFile does not exist.');
			return;
		}
		var libFileContents = File.getContent(libFile);
		final events:Array<Event> = [];
		final libsXML:Access = new Access(Xml.parse(libFileContents).firstElement());

		function handleLib(libNode:Access) {
			switch(libNode.name) {
				case "lib" | "git" | "custom":
					final lib:Library = {
						name: libNode.att.name,
						type: libNode.name,
						skipDeps: libNode.has.skipDeps ? libNode.att.skipDeps == "true" : false,
					};
					if (libNode.has.global) lib.global = libNode.att.global;
					switch (lib.type) {
						case "lib":
							if (libNode.has.version) lib.version = libNode.att.version;
						case "git":
							if (libNode.has.url) lib.url = libNode.att.url;
							if (libNode.has.ref) lib.ref = libNode.att.ref;
					}
					events.push({
						type: INSTALL,
						data: lib
					});
				case "cmd":
					events.push({
						type: CMD,
						data: {
							inLib: libNode.has.inLib ? libNode.att.inLib : null,
							dir: libNode.has.dir ? libNode.att.dir : null,
							lines: {
								if(Lambda.count(libNode.nodes.line) > 0)
								[
									for(line in libNode.nodes.line)
										line.innerData
								];
								else
								[
									libNode.has.cmd ? libNode.att.cmd : "echo 'No command specified'"
								];
							}
						}
					});
				case "print":
					events.push({
						type: PRINT,
						data: {
							text: libNode.innerData,
							pretty: libNode.has.pretty && libNode.att.pretty == "true"
						}
					});
				default:
					Sys.println('Unknown library type ${libNode.name}');
			}
		}

		final platform = switch(Sys.systemName()) {
			case "Windows": "windows";
			case "Mac": "mac";
			case "Linux": "linux";
			case def: def.toLowerCase();
		}

		function lexer(limitedInput:String):ArrayIterator<Array<String>>{
			//I kinda just brute forced this lol
			var results:Array<Dynamic> = [];
			var operands:Array<String> = [];
			var splits = limitedInput.split(")");
			for( xCur in splits ){
				var s = xCur+"}"; 
				var x = 0;
				
				while(x<s.length){
					var inputCode = 1;
					var wordName = new StringBuf();
					for (i in x...s.length){
						var charI = s.charAt(i);

						if(charI=="(" || charI==" "){
							inputCode = 0;
							if(charI!=" ")
								wordName.add(charI);
						}


						if(charI==")" || charI=="}"){
							if(charI!="}")
								wordName.add(charI);
							
							var thing = wordName.toString();
							if(thing.length != 0)
								results.push([thing, charI]);
							inputCode = 3;
							x++;
						}
 
						if(charI=="|"||charI=="&"){
							operands.push(charI);

							var thing = wordName.toString();
							if(thing.length != 0)
								results.push([thing, charI]);
							inputCode = 3;
						}
						
						
						switch(inputCode){
							case 0: inputCode = 1;
							case 1: wordName.add(charI);
							case 3: inputCode = 1; 
								wordName = new StringBuf();
						}				
						x++;
					}
				}
				
				if(results.length==0)
					results.push(s);
			}
			
			
			return new ArrayIterator(results);
		}

		function lexParser(pieces:ArrayIterator<Array<String>>, inargs:Array<String>){
			var boolToReturn = true;
			var iter = 0;
			var lastOperand="";
			for (piece in pieces){
				var argExists = inargs.indexOf(piece[0])>0;
				//trace(argExists + "; "+ piece[0] + "; " + piece[1] );
				if(iter==0){
					boolToReturn = argExists;
				}

				if(lastOperand.length > 0){
					switch(lastOperand){
						case "|": boolToReturn = boolToReturn || argExists;
						case "&": boolToReturn = boolToReturn && argExists;
					}
				}

				lastOperand = piece[1];
				iter++;
			} 
			//trace(boolToReturn);
			return boolToReturn;
			
		}

		function parse(libNode:Access) {
			if(libNode.name == "if" || libNode.name == "unless") {
				var cond = libNode.att.cond;
				cond = cond.replace("||", "|");
				cond = cond.replace("&&", "&");
				var t = lexer(cond+"}");
				//trace("{");
				if(!lexParser(t, args)){
					return;
				}
				
				for(child in libNode.elements) {
					parse(child);
				}
				return;
			} else {
				handleLib(libNode);
			}
		}

		if(args.indexOf("-D")==-1){
			args.push("all");
		}
		args.push(platform);

		var SILENT = args.indexOf("silent-progress")>0;
		var FAST = args.indexOf("fast")>0;
		
		for (libNode in libsXML.elements) {
			parse(libNode);
		}

		var hasGit = false;
		try hasGit = new Process('git --version').exitCode(true) == 0 catch (_) {}  // if git doesnt exist it'll crash the process, in vswhere i check before if it exists since its windows only so thats a diff story  - Nex
		if (/*CHECK_GIT &&*/ Lambda.exists(events, e -> e.type == INSTALL && (e.data:Library).type == "git") && !hasGit) {
			prettyPrint([
				"!! ERROR !!",
				"Git is required to install the engine's libraries but it was not found on your system.",
				"Please install Git (https://git-scm.com/downloads) and run this setup again!"
			].join("\n"));
			return;
		}

		var commandSuffix = " --always";
		//if (SILENT) commandSuffix += " --quiet";

		function command(cmd:String) {
			Sys.println(cmd); // TODO: ansi color
			Sys.command(cmd);
		}

		for (event in events) {
			switch(event.type) {
				case INSTALL:
					var lib:Library = event.data;
					var globalSuffix:Null<String> = lib.global == "true" ? " --global" : "";
					var skipDeps = lib.skipDeps ? " --skip-dependencies" : "";
					var commandPrefix = commandSuffix + globalSuffix + skipDeps;// + " --no-timeout";
					switch(lib.type) {
						case "lib":
							prettyPrint((lib.global == "true" ? "Globally installing" : "Locally installing") + ' "${lib.name}"...');
							command('haxelib$commandPrefix install ${lib.name} ${lib.version != null ? " " + lib.version : " "}');
						case "git":
							prettyPrint((lib.global == "true" ? "Globally installing" : "Locally installing") + ' "${lib.name}" from git url "${lib.url}"');
							if(FAST) {
								var oldcwd = Sys.getCwd();
								var newCwd = oldcwd + "/.haxelib/" + lib.name + "/";
								var newCwdGit = newCwd + "git/";
								addMissingFolders(newCwdGit);
								Sys.setCwd(newCwd);
								File.saveContent(".current", "git");
								if(FileSystem.exists(newCwdGit)) recursiveDelete(newCwdGit);
								command('git clone ${lib.url} ${lib.name} --depth 1${lib.ref != null ? " --branch " + lib.ref : ""} --progress');
								FileSystem.rename(newCwd + lib.name, newCwdGit);
								Sys.setCwd(oldcwd);
							} else {
								command('haxelib$commandPrefix git ${lib.name} ${lib.url}${lib.ref != null ? ' ${lib.ref}' : ''}');
							}
						case "custom":
							command('haxelib$commandPrefix dev ${lib.name} "./libraries/${lib.name}"');
						default:
							prettyPrint('Cannot resolve library of type "${lib.type}"');
					}
				case CMD:
					var cmd:CmdData = event.data;
					var lib = cmd.inLib;
					var dir = "";
					if(cmd.dir != null) {
						dir = "/" + cmd.dir;
					}
					var oldCwd = Sys.getCwd();
					if(lib != null) {
						final libPrefix = '.haxelib/$lib';
						if(FileSystem.exists(libPrefix)) {
							if(FileSystem.exists(libPrefix + '/.dev')) { // haxelib dev
								final devPath = File.getContent(libPrefix + '/.dev');
								if(!FileSystem.exists(devPath)) {
									Sys.println('Cannot find dev path $devPath for $lib');
									Sys.setCwd(oldCwd);
									continue;
								}
								Sys.setCwd(devPath + dir);
							} else if(FileSystem.exists(libPrefix + '/.current')) {
								final rawVersion = StringTools.trim(File.getContent(libPrefix + '/.current'));
								final version = FileSystem.exists(libPrefix + '/$rawVersion') ? rawVersion : StringTools.replace(rawVersion, ".", ",");
								if(!FileSystem.exists(libPrefix + '/$version')) {
									Sys.println('Cannot find version $rawVersion of $lib');
									Sys.setCwd(oldCwd);
									continue;
								}
								Sys.setCwd(libPrefix + '/$version' + dir);
							} else {
								Sys.println('Cannot find .dev or .current file in $libPrefix');
								Sys.setCwd(oldCwd);
								continue;
							}
						}
					}
					for(line in cmd.lines) {
						final line = StringTools.replace(line, "$PLATFORM", platform);
						//Sys.println(line);
						command(line);
					}
					Sys.setCwd(oldCwd);
				case PRINT:
					final data:PrintData = event.data;
					if(data.pretty)
						prettyPrint(data.text);
					else
						Sys.println(data.text);
			}
		}
		//trace(events);
	}
}

typedef Library = {
	var name:String;
	var type:String;
	var skipDeps:Bool;
	var ?global:String;
	var ?recursive:String;
	var ?version:String;
	var ?ref:String;
	var ?url:String;
}

typedef Event = {
	var type:EventType;
	var data:Dynamic;
}

typedef CmdData = {
	var inLib:String;
	var dir:String;
	var lines:Array<String>;
}

typedef PrintData = {
	var text:String;
	var ?pretty:Bool;
}

enum abstract EventType(Int) {
	var INSTALL = 0;
	var CMD = 1;
	var PRINT = 2;
}
