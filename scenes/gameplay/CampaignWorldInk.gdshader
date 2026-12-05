shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://scenes/gameplay/InkFields.gdshaderinc"
#include "LanternWash.gdshaderinc"
#include "SurfaceRelief.gdshaderinc"
#include "CampaignArchitectureInk.gdshaderinc"
global uniform float beat_pulse;
global uniform float fever_blend;
uniform sampler2D wash : repeat_enable,filter_linear_mipmap;
uniform sampler2D architecture : source_color,repeat_disable,filter_linear_mipmap_anisotropic;
uniform sampler2D masonry : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform vec4 mist : source_color = vec4(.86,.86,.75,1.);
uniform float night = 0.0;
uniform sampler2D surface_relief : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float relief_strength = 0.0;
uniform bool warm_wash = false;
uniform bool stone_paving = true;
uniform bool directional_wash = false;
uniform bool stockade = false;
uniform sampler2D cliff_paint : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D road_paint : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform float road_row;
uniform int contact_count = 0;
uniform vec4 contacts[12];
uniform float kind = 0.0;
uniform bool distant = false;
uniform int lamp_count = 0;
uniform vec4 lamps[16];
uniform bool follow_fog = false;
uniform vec4 interior_plane = vec4(0.);
uniform vec3 focus = vec3(0.);
uniform vec3 hero_foot = vec3(0.);
uniform sampler2D mural : source_color,filter_linear_mipmap,repeat_disable;
varying vec3 place;
varying vec3 face;
vec3 linear_pigment(vec3 srgb){return pow((max(srgb,vec3(0.0))+.055)/1.055,vec3(2.4));}
vec3 tile(vec2 uv,vec2 slot){
	vec2 inside=clamp(warm_wash ? 1.-abs(fract(uv*.5)*2.-1.) : fract(uv),vec2(.005),vec2(.995));
	return texture(architecture,(inside+slot)*.5).rgb;
}
void vertex(){place=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;face=safe_normalize(MODEL_NORMAL_MATRIX*NORMAL);}
void fragment(){
	// Compute screen-space footprints unconditionally outside non-uniform branches (shader-art-coding rule).
	vec2 uv_fw = fwidth(UV);
	vec3 place_dx = dFdx(place);
	vec3 place_dy = dFdy(place);
	vec2 xz_fw = abs(place_dx.xz) + abs(place_dy.xz);
	if(follow_fog && !warm_wash && (distant || kind==2. || (kind>=4. && kind<=7.) || kind==9.) && dot(place,interior_plane.xyz)>interior_plane.w)discard;
	vec3 n=safe_normalize(face);
	vec3 weights=pow(abs(n),vec3(5.));weights/=max(weights.x+weights.y+weights.z,0.0001);
	float value=texture(wash,place.xy*.115).r*weights.z+texture(wash,place.zy*.115).r*weights.x+texture(wash,place.xz*.095).r*weights.y;
	float facing=abs(dot(safe_normalize(NORMAL),VIEW));
	float edge=1.-smoothstep(.02,.09,facing);
	bool architecture_surface=kind>=4. && kind<=6.;
	float camera_distance = length(place-CAMERA_POSITION_WORLD);
	vec3 lit_normal = n;
	if (relief_strength > 0. && camera_distance < 29.) {
		vec3 relief = projected_relief(surface_relief, place*.38, place_dx*.38, place_dy*.38, n, weights);
		relief *= relief_strength*(1.-smoothstep(12.,29.,camera_distance));
		lit_normal = normalize(n+relief);
		vec3 view_relief = mat3(VIEW_MATRIX)*relief;
		NORMAL = normalize(NORMAL+(FRONT_FACING ? view_relief : -view_relief));
	}
	float key=dot(lit_normal,normalize(vec3(-.3,.8,.4)));
	float shade=1.-smoothstep(-.08,.16,key+.15*(value-.5));
	vec3 ink=COLOR.rgb*(1.-.12*shade);
	if(!distant && !warm_wash && kind>=4.){
		vec2 slot=kind==4. ? vec2(1.,0.) : kind==5. ? vec2(0.,1.) : kind==6. ? vec2(0.,0.) : vec2(1.,1.);
		float scale=kind==5. ? .72 : kind==6. ? .21 : .46;
		vec3 painted=tile(place.xy*scale,slot)*weights.z+tile(place.zy*scale,slot)*weights.x+tile(place.xz*scale,slot)*weights.y;
		ink=mix(ink,painted,kind==6. ? .09 : .24);
	}
	ink*=mix(.90,1.04,smoothstep(.16,.84,value));
	if(!distant && kind==3.){
		float stratum=texture(wash,vec2(place.x*.061+place.y*.027,place.y*.16+place.z*.04)).r;
		ink*=mix(.81,1.10,smoothstep(.14,.83,stratum));
	}
	if(!distant && kind==4.){
		float grain=texture(wash,vec2(place.x*.15+place.z*.11,place.y*.025)).r;
		ink*=mix(.90,1.06,smoothstep(.12,.86,grain));
	}
	if(kind==8.)ink=COLOR.rgb*mix(.83,1.08,smoothstep(.15,.85,value));
	ink*=1.-.22*edge;
	if(kind==1.){
		float wet=texture(wash,vec2(place.x*.045,place.z*.055+TIME*.004)).r;
		float ripple=pow(max(0.,sin(place.z*5.0+place.x*.19+TIME*.8+wet*2.)),16.);
		ink=mix(ink,vec3(.83,.86,.76),ripple*.23);
	}
	if(kind==2.) ink=mix(ink,vec3(.72,.45,.18),.25+night*.25);
	ink=mix(ink,ink*vec3(.53,.65,.76),night*.70);
	float depth=follow_fog ? max(0.,camera_distance-8.) : max(0.,-place.z-2.);
	float fog=1.-exp(-depth*.022);
	ALBEDO=mix(ink,mist.rgb,fog*.65);
	EMISSION=mist.rgb*fog*.14;
	if(distant){EMISSION=mix(ink*.85,mist.rgb,clamp(fog*.72+.10,.0,.82));ALBEDO=vec3(0.);}
	if(warm_wash){
		// Daylight is painted as two broad ink values, independent of PBR highlights.
		float level=smoothstep(-.12,.15,key);
		vec3 paper=linear_pigment(vec3(.96,.92,.81));
		vec3 pigment=COLOR.rgb;
		if(kind==6.)pigment=mix(linear_pigment(vec3(.48,.57,.53)),linear_pigment(vec3(.97,.94,.84)),level);
		else if(kind==5.)pigment=mix(linear_pigment(vec3(.065,.13,.14)),linear_pigment(vec3(.25,.37,.36)),level);
		else if(kind==8.)pigment*=mix(vec3(.49,.59,.55),vec3(.91,.92,.78),level);
		else if(kind==4.)pigment=mix(COLOR.rgb*vec3(.52,.63,.65),COLOR.rgb*vec3(1.12,1.03,.80),level);
		else pigment*=mix(vec3(.55,.66,.66),vec3(1.05,1.03,.88),level);
		if(!distant && (kind>=3. && kind<=8.)){
			bool timber=kind==4. || (kind==8. && COLOR.r-COLOR.g>.025);
			vec2 slot=kind==6. ? vec2(0.,0.) : timber ? vec2(1.,0.) : kind==5. ? vec2(0.,1.) : vec2(1.,1.);
			vec3 painted=tile(UV*((kind==8. && !timber) || kind==3. ? .45 : 1.),slot);
			float grain=dot(painted,vec3(.27,.56,.17));
			float center=kind==6. ? .65 : timber ? .12 : kind==5. ? .24 : .29;
			float relief=clamp(grain/center,.45,1.65);
			float strength=kind==6. ? .15 : timber ? .38 : kind==8. ? .10 : kind==3. ? .20 : .30;
			if(directional_wash && timber)strength=.20;
			pigment*=mix(1.,relief,strength);
			pigment=mix(pigment,painted*mix(.55,1.,level),kind==6. ? .04 : .08);
		}
		if(stone_paving && kind==8. && COLOR.r>.13 && COLOR.r-COLOR.g<=.025){
			// The route's original UV keeps the paving on the curved lane.
			// Large worn slabs define the walkable strip; courtyard edges stay quiet.
			vec2 stones=vec2(UV.x*3.,(1.-UV.y)*4.4);
			stones.x+=mod(floor(stones.y),2.)*.5;
			vec2 cell=fract(stones);
			vec2 margin=min(cell,1.-cell);
			float seam=min(margin.x,margin.y)+(value-.5)*.025;
			float aa=max(uv_fw.x*3.,uv_fw.y*4.4);
			float joint=1.-smoothstep(.012-aa,.035+aa,seam);
			float paving=1.-smoothstep(.34,.67,abs(1.-UV.y));
			float slab=hash12(floor(stones));
			vec3 stone=mix(linear_pigment(vec3(.61,.66,.61)),linear_pigment(vec3(.83,.80,.67)),.35+.35*slab);
			stone*=mix(.88,1.03,value)*(1.-joint*.22);
			pigment=mix(pigment,stone,paving*.82);
		}
		pigment*=mix(.975,1.018,smoothstep(.20,.80,value));
		pigment*=1.-edge*.12;
		if(kind==10.){
			vec2 bank_uv=vec2(place.x*.082+place.z*.057,place.y*.112+place.z*.048);
			vec3 brush_rock=texture(cliff_paint,bank_uv).rgb;
			float pool=dot(brush_rock,vec3(.27,.56,.17));
			float turf=smoothstep(.63,.93,n.y)*smoothstep(-10.45,-8.8,place.y);
			vec3 bed=mix(linear_pigment(vec3(.28,.36,.34)),linear_pigment(vec3(.73,.71,.58)),smoothstep(.055,.41,pool));
			vec3 moss=mix(linear_pigment(vec3(.34,.42,.35)),linear_pigment(vec3(.60,.64,.49)),smoothstep(.24,.77,value));
			pigment=mix(bed,moss,turf*.83)*mix(.85,1.02,level);
		}
		if(directional_wash && (kind==3. || (kind==8. && COLOR.r-COLOR.g<=.025))){
			float mineral=dot(pigment,vec3(.27,.56,.17));
			pigment=mix(pigment,mineral*vec3(1.03,1.04,.98),.58);
		}
		float veil=1.-exp(-max(0.,camera_distance-(directional_wash ? 38. : 27.))*(directional_wash ? .007 : .012));
		// Height-banded Xuan-paper valley mist: softly veils lower slopes & piers while ridges break cleanly above.
		float mist_drift = .78 + .22 * sin(place.x * .085 + place.z * .065 + TIME * .14);
		float low_veil = exp(-pow((place.y - 1.4) / 4.8, 2.0)) * smoothstep(14.0, 48.0, camera_distance) * mist_drift * .24;
		pigment=mix(pigment,paper,clamp(veil*.66+low_veil, 0.0, .82));
		if(distant){
			float strata=texture(wash,vec2(place.x*.032+place.z*.019+place.y*.022,place.y*.080)).r;
			float fold=smoothstep(-.15,.44,n.x*.9+n.z*.36+strata*.68-.30);
			vec3 mountain=mix(linear_pigment(vec3(.34,.47,.47)),linear_pigment(vec3(.63,.69,.61)),fold);
			float low_mist=(1.-smoothstep(-6.,13.,place.y)) * mist_drift;
			pigment=mix(mountain,paper,clamp(.06+veil*.35+low_mist*.24,0.,.76));
		}
		if(kind==7. && abs(n.y)<.55){
			vec2 course=vec2(dot(place.xz,abs(n.zx))*.135,-place.y*.33);
			vec3 blocks=texture(masonry,vec2(fract(course.x),.009+.48*fract(course.y))).rgb;
			pigment=mix(pigment,blocks*mix(.76,1.05,level),.53);
		}
		if(kind==8. || kind==4.){
			float contact=0.;
			for(int i=0;i<contact_count;i++){
				vec2 delta=(place.xz-contacts[i].xz)*vec2(1.8,4.0);
				float pool=exp(-dot(delta,delta)*1.8)*(1.-smoothstep(.12,.42,abs(place.y-contacts[i].y)));
				contact=max(contact,pool*contacts[i].w);
			}
			pigment*=1.-contact*.34*mix(.86,1.0,value);
		}
		ALBEDO=distant ? vec3(0.) : pigment*(directional_wash ? 1.12 : .35);
		EMISSION=pigment*(distant ? 1. : directional_wash ? .10 : .65);
	}
	if(night>.5){
		// Broad ink values carry the night scene; lantern paper is the warm accent.
		float pigment=dot(ink,vec3(.27,.56,.17));
		vec3 moon=pigment*mix(vec3(.32,.39,.46),vec3(.72,.80,.84),smoothstep(-.10,.08,key));
		moon*=mix(kind==6. ? .96 : .86,kind==6. ? 1.02 : 1.06,smoothstep(.15,.85,value));
		if(kind==8.){
			vec2 slab=place.xz*vec2(.80,1.45);
			slab.x+=.5*mod(floor(slab.y),2.);
			vec2 lip=min(fract(slab),1.-fract(slab));
			float edge_distance=min(lip.x,lip.y);
			float slab_fw=max(xz_fw.x*.80,xz_fw.y*1.45);
			float joint=1.-smoothstep(.012,.030+slab_fw,edge_distance);
			float wet=texture(wash,place.xz*.13).r;
			float paving=step(.7,abs(n.y));
			moon=vec3(dot(COLOR.rgb,vec3(.27,.56,.17)))*vec3(.55,.60,.64)*mix(.87,1.11,wet);
			moon*=1.-joint*paving*.05;
		}
		if(kind==3. && !distant)moon=COLOR.rgb*vec3(.36,.44,.50)*mix(.96,1.03,value);
		moon*=1.-edge*.30;
		float haze=1.-exp(-max(0.,depth-14.)*.018);
		moon=mix(moon,mist.rgb,haze*.65);
		if(kind==8.){
			float contact=exp(-dot((place.xz-hero_foot.xz)*vec2(1.4,2.4),(place.xz-hero_foot.xz)*vec2(1.4,2.4))*1.4);
			moon*=1.-contact*.30*(1.-smoothstep(.06,.45,abs(place.y-hero_foot.y)));
		}
		if(kind==2.)moon=vec3(.82,.54,.22)*mix(.85,1.14,value);
		if(kind==9.)moon=texture(mural,UV).rgb*vec3(.55,.58,.55);
		if(distant)moon=mix(COLOR.rgb*vec3(.43,.52,.59)*mix(.64,1.08,value),mist.rgb,.26+haze*.58);
		ALBEDO=moon*.90;
		EMISSION=moon*.46;
	}
	if(distant){
		// Project on all three axes. Valleys seen nearly end-on still have
		// brushwork across the width of the rock face.
		vec3 rock=texture(cliff_paint,place.zy*vec2(.042,-.048)).rgb*weights.x
			+texture(cliff_paint,place.xz*.047).rgb*weights.y
			+texture(cliff_paint,place.xy*vec2(.042,-.048)).rgb*weights.z;
		float mineral=dot(rock,vec3(.27,.56,.17));
		vec3 stone=night>.5 ? mix(linear_pigment(vec3(.19,.25,.35)),mist.rgb,mineral) :
			mix(linear_pigment(stockade ? vec3(.36,.35,.32) : vec3(.30,.40,.38)),mist.rgb,mineral);
		float air=1.-exp(-camera_distance*.008);
		// Keep upper mountain silhouettes dark & legible while veiling the foot of the ridge in drifting mist.
		float foot_mist = exp(-pow((place.y - 1.0) / 6.5, 2.0)) * (.78 + .22 * sin(place.x * .06 + place.z * .05 + TIME * .11)) * .28;
		ALBEDO=vec3(0.);
		EMISSION=mix(stone*(.72+.30*smoothstep(-.24,.42,key)),mist.rgb,clamp(.10+.32*air+foot_mist,0.0,.78));
	}else if(night>.5){
		// Indigo shadows keep the limewash and arch stones distinct at night.
		vec3 slate=linear_pigment(vec3(.26,.31,.40));
		vec3 lime=linear_pigment(vec3(.64,.66,.70));
		float value_ink=clamp(dot(ink,vec3(.27,.56,.17)),.0,1.);
		vec3 print=mix(slate*.44,lime,pow(value_ink,.63));
		if(kind==7. || kind==8.){
			vec2 masonry_uv=vec2(dot(place.xz,vec2(.31,.18)),-place.y*.28+place.z*.09);
			vec3 stone=texture(masonry,vec2(fract(masonry_uv.x),.018+.45*fract(masonry_uv.y))).rgb;
			float joints=clamp(dot(stone,vec3(.27,.56,.17))*2.4,.35,1.18);
			print*=mix(.68,1.13,joints);
		}
		if(kind==4. || kind==5.)print*=vec3(.71,.77,.86);
		if(kind!=2. && kind!=9.){
			print=mix(print,mist.rgb,clamp((depth-14.)*.004,0.,.48));
			ALBEDO=mix(ALBEDO,print,.72);
			EMISSION=mix(EMISSION,print*.64,.72);
		}
	}else if(stockade){
		float v=dot(EMISSION+ALBEDO,vec3(.27,.56,.17));
		vec3 umber=mix(vec3(.082,.061,.047),vec3(.55,.41,.26),smoothstep(.025,.70,v));
		if(kind==3. || kind==8. || kind==4.){
			vec2 brush_uv=vec2(place.x*.19+place.z*.12,place.y*.20+place.z*.14);
			vec3 brush=tile(brush_uv,kind==4. ? vec2(1.,0.) : vec2(1.,1.));
			float grain=clamp(dot(brush,vec3(.27,.56,.17))*3.7,.42,1.45);
			umber*=mix(.86,1.08,grain);
			ALBEDO=mix(ALBEDO,umber,.55);
			EMISSION+=umber*.32;
		}
	}
	if(!distant && kind==8. && n.y>.64){
		bool planks=night<.5 && COLOR.r-COLOR.g>.025;
		vec2 surface=UV*vec2(.48,.61);
		float row=road_row;
		vec3 pigment=texture(road_paint,vec2(surface.x,row+.009+.232*(1.-abs(fract(surface.y*.5)*2.-1.)))).rgb;
		if(planks){
			float seam=abs(fract(UV.x*8.1)-.5);
			float edge_soft=uv_fw.x*8.1+.012;
			pigment=tile(UV*vec2(.46,1.45),vec2(1.,0.))*(.78+.22*smoothstep(.008,edge_soft+.023,seam));
		}
		pigment*=night>.5 ? vec3(.53,.62,.81) : vec3(1.04,1.,.92);
		ALBEDO=mix(ALBEDO,pigment,.58);
		EMISSION=mix(EMISSION,pigment*(night>.5 ? .52 : .32),.72);
	}
	if (night>.5 && !distant && kind!=2. && kind!=9.) {
		float lamplight=0.;
		float glints=0.;
		bool floor_surface=kind==8.;
		bool paving=floor_surface && n.y>.72;
		vec3 wash_normal=floor_surface ? vec3(0.,1.,0.) : n;
		vec3 reflected_eye=reflect(-safe_normalize(CAMERA_POSITION_WORLD-place),n);
		for (int i=0; i<lamp_count; i++) {
			float pool=lantern_wash(place,wash_normal,lamps[i]);
			lamplight=max(lamplight,pool);
			if (paving) {
				float catch_light=pow(clamp(dot(reflected_eye,safe_normalize(lamps[i].xyz-place)),0.,1.),18.);
				glints=max(glints,pool*catch_light);
			}
		}
		float wall_pool=smoothstep(.14,.90,lamplight)*.76;
		float wash_weight=(floor_surface ? lamplight : wall_pool)*(.92+.07*beat_pulse)*mix(.82,1.05,value);
		ALBEDO*=mix(vec3(1.),vec3(1.11,.88,.63),wash_weight);
		EMISSION=mix(EMISSION,EMISSION*vec3(1.12,.93,.69)+vec3(.40,.144,.034),wash_weight*(floor_surface ? .84 : .88));
		EMISSION+=vec3(.21,.087,.025)*glints*smoothstep(.30,.76,value);
	}
	#if CURRENT_RENDERER != RENDERER_FORWARD_PLUS
		if (architecture_surface) {
			float profile=(1.-smoothstep(.04,.19,facing))*(1.-smoothstep(12.,38.,camera_distance));
			ALBEDO*=1.-profile*.38;
			EMISSION*=1.-profile*.38;
		}
	#endif
	EMISSION = dither_tpdf(EMISSION, FRAGCOORD.xy);
	ROUGHNESS=kind==1. ? .27 : architecture_surface ? ARCHITECTURE_ROUGHNESS : .91;
	SPECULAR=kind==1. ? .60 : .12;
}
void light(){
	float tone=.38+.62*smoothstep(-.14,.20,dot(NORMAL,LIGHT));
	if(directional_wash)DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*(.25+.75*smoothstep(-.08,.30,dot(NORMAL,LIGHT)))/3.14159265;
	else if(warm_wash)DIFFUSE_LIGHT+=ALBEDO*dot(LIGHT_COLOR,vec3(.333333))*ATTENUATION/(3.14159265*1.35);
	else DIFFUSE_LIGHT+=ALBEDO*LIGHT_COLOR*ATTENUATION*tone/3.14159265;
}
