float START_OFF = 1; // Light on/off spawnflag
void() Light_setup; // Definition from Lights.qc
void(string soundfile, float volume) doambient; // drom Ambient.qc
void() light = // Basic Light
{
 // A light nothing can switch is fully baked into the map, so free its edict:
 // maps hold thousands of lights and the entity count is limited.
 if (!self.targetname) {remove(self); return;}
 Light_setup(); // Setup Light
};
void() light_fluoro = // Light with hum ambient
{
 Light_setup(); // Setup Light
 doambient("ambience/fl_hum1.wav", 0.5);
};
void() light_fluorospark = // Light with buzz ambient
{
 if (!self.style) {self.style = 10;} // Sparking flicker unless the mapper picked a style
 Light_setup(); // Setup Light
 doambient("ambience/buzz1.wav", 0.5);
};
void() light_globe = // Light with visible globe
{
 Precache_Set("progs/s_light.spr"); // Set model
 makestatic(self); // Static entity. Never changes.
};
void() light_torch_small_walltorch = // Light with visible wall torch
{
 Precache_Set("progs/flame.mdl"); // Set model
 doambient("ambience/fire1.wav", 0.5);
 makestatic(self); // Static entity. Never changes.
};                                      
void() light_flame_small_yellow = // Light with small flame & fire sound
{
 Precache_Set("progs/flame2.mdl"); // Set model
 doambient("ambience/fire1.wav", 0.5);
 makestatic(self); // Static entity. Never changes.
};
void() light_flame_large_yellow = // Light with larger flame & fire sound
{
 Precache_Set("progs/flame2.mdl"); // Set model
 doambient("ambience/fire1.wav", 0.5);
 self.frame = 1; // Switch to second frame (large)
 makestatic(self); // Static entity. Never changes.
};
void() light_flame_small_white = // Light with small flame & fire sound
{
 Precache_Set("progs/flame2.mdl"); // Set model
 doambient("ambience/fire1.wav", 0.5);
 makestatic(self); // Static entity. Never changes.
};                       
void() Light_use = // Targeted lights toggle between off ('a') and normal ('m')
{
 if (self.spawnflags & START_OFF)
 {
  lightstyle(self.style, "m");
  self.spawnflags = self.spawnflags - START_OFF;
 }
 else
 {
  lightstyle(self.style, "a");
  self.spawnflags = self.spawnflags + START_OFF;
 }
};
void() Light_setup = // Set light on or off, as per spawnflags
{
 if (self.style < 32) {return;} // Dont switch other styles.
 self.use = Light_use; // Styles 32 and up are switchable
 if (self.spawnflags & START_OFF)
  lightstyle(self.style, "a"); // If light starts off, set it off.
 else
  lightstyle(self.style, "m"); // If light starts ON, turn in ON. Simple :)
};
void() LightStyles_setup = { // Setup light animation tables. 'a' is total darkness, 'z' is maxbright.
                                                     lightstyle(0,"m"); // Style 0: Normal
                                                     lightstyle(1,"mmnmmommommnonmmonqnmmo"); // Style 1: Flicker
                                                     lightstyle(2,"abcdefghijklmnopqrstuvwxyzyxwvutsrqponmlkjihgfedcba");
                                                     lightstyle(3,"mmmmmaaaaammmmmaaaaaabcdefgabcdefg");
                                                     lightstyle(4,"mamamamamama"); 
                                                     lightstyle(5,"jklmnopqrstuvwxyzyxwvutsrqponmlkj");
                                                     lightstyle(6,"nmonqnmomnmomomno"); 
                                                     lightstyle(7,"mmmaaaabcdefgmmmmaaaammmaamm");
                                                     lightstyle(8,"mmmaaammmaaammmabcdefaaaammmmabcdefmmmaaaa");
                                                     lightstyle(9,"aaaaaaaazzzzzzzz");
                                                     lightstyle(10,"mmamammmmammamamaaamammma");
                                                     lightstyle(11,"abcdefghijklmnopqrrqponmlkjihgfedcba");
                                                     lightstyle(63,"a"); // Style 63: Off, for testing
};

void() event_lightning =
{
        //self.use = lightning_use;
};
