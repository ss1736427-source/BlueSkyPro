import earcut from './earcut.mjs';

// Coordinates remain relative to each polygon to retain precision at high zoom.
// The world matrix expects x/y in pixels and z in metres. No DEM lookup.
export function mesh(feature, mercator) {
    const p = feature.properties;
    if (!p.verticalVolumeEligible || !p.terrainPlaneFlat || feature.geometry.type !== 'Polygon') return null;
    const bottom = p.renderBaseMeters, top = p.renderUpperMeters;
    if (!Number.isFinite(bottom) || !Number.isFinite(top) || top <= bottom) return null;
    const xy = [], holes = [], vertices = [];
    let origin;
    const vertex = (i,z,light) => vertices.push(xy[2*i],xy[2*i+1],z,light);
    for (const ring of feature.geometry.coordinates) {
        if (ring.length < 4) return null;
        const start = xy.length / 2;
        if (start) holes.push(start);
        for (const coord of ring) {
            const c = mercator.fromLngLat(coord);
            if (!origin) origin = c;
            const x = c.x-origin.x;
            xy.push(x-Math.round(x),c.y-origin.y);
        }
        const end = xy.length / 2;
        for (let i=start;i<end;i++) {
            const j=i+1===end?start:i+1;
            const dx=xy[2*j]-xy[2*i],dy=xy[2*j+1]-xy[2*i+1];
            if (!dx && !dy) continue;
            const shade=0.65+0.25*Math.abs(dx)/Math.hypot(dx,dy);
            vertex(i,bottom,shade); vertex(j,bottom,shade); vertex(j,top,shade);
            vertex(i,bottom,shade); vertex(j,top,shade); vertex(i,top,shade);
        }
    }
    if (!origin) return null;
    const triangles = earcut(xy,holes);
    if (!triangles.length) return null;
    for (const i of triangles) vertex(i,top,1);
    for (const i of triangles) vertex(i,bottom,0.6);
    return {origin,vertices:new Float32Array(vertices),properties:p};
}

export function fixedVolumes(gl, mercator) {
    const program=gl.createProgram();
    function attach(type,code) {
        const shader=gl.createShader(type);
        gl.shaderSource(shader,code);
        gl.compileShader(shader);
        if (!gl.getShaderParameter(shader,gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(shader));
        gl.attachShader(program,shader);
        gl.deleteShader(shader);
    }
    attach(gl.VERTEX_SHADER,`#version 300 es
        layout(location=0) in vec4 point;
        uniform mat4 projection;
        out float shade;
        void main(){shade=point.w;gl_Position=projection*vec4(point.xyz,1.0);}`);
    attach(gl.FRAGMENT_SHADER,`#version 300 es
        precision mediump float;
        in float shade;
        uniform vec4 color;
        out vec4 result;
        void main(){result=vec4(color.rgb*shade*color.a,color.a);}`);
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program,gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(program));
    const matrix=gl.getUniformLocation(program,'projection'),color=gl.getUniformLocation(program,'color');
    const vao=gl.createVertexArray(),buffer=gl.createBuffer();
    let source=null,parts=[];
    return {
        draw(features,m,size,center) {
            const oldVao=gl.getParameter(gl.VERTEX_ARRAY_BINDING),oldBuffer=gl.getParameter(gl.ARRAY_BUFFER_BINDING);
            const cull=gl.isEnabled(gl.CULL_FACE),write=gl.getParameter(gl.DEPTH_WRITEMASK);
            gl.bindVertexArray(vao);
            gl.bindBuffer(gl.ARRAY_BUFFER,buffer);
            try {
                if (features!==source) {
                    const meshes=features.map(f=>mesh(f,mercator)).filter(Boolean);
                    gl.bufferData(gl.ARRAY_BUFFER,meshes.reduce((n,f)=>n+f.vertices.byteLength,0),gl.STATIC_DRAW);
                    let offset=0;
                    parts=meshes.map(f=>{
                        gl.bufferSubData(gl.ARRAY_BUFFER,offset,f.vertices);
                        const start=offset/16;
                        offset+=f.vertices.byteLength;
                        return {start,count:f.vertices.length/4,origin:f.origin,p:f.properties};
                    });
                    source=features;
                    gl.enableVertexAttribArray(0);
                    gl.vertexAttribPointer(0,4,gl.FLOAT,false,16,0);
                }
                gl.useProgram(program);
                gl.disable(gl.CULL_FACE);
                gl.depthMask(false);
                const local=new Float32Array(m);
                for(let i=0;i<8;i++) local[i]=m[i]*size;
                for (const {start,count,origin,p} of parts) {
                    const x=(origin.x+Math.round(center-origin.x))*size,y=origin.y*size;
                    for(let i=0;i<4;i++) local[12+i]=m[12+i]+m[i]*x+m[i+4]*y;
                    gl.uniformMatrix4fv(matrix,false,local);
                    const rgb=p.selected?0x32ffff:parseInt((p.zoneColor||'#FFB020').slice(1),16);
                    gl.uniform4f(color,(rgb>>16&255)/255,(rgb>>8&255)/255,(rgb&255)/255,p.selected?0.31:0.19);
                    gl.drawArrays(gl.TRIANGLES,start,count);
                }
            } finally {
                gl.depthMask(write);
                if(cull) gl.enable(gl.CULL_FACE);
                gl.bindVertexArray(oldVao);
                gl.bindBuffer(gl.ARRAY_BUFFER,oldBuffer);
            }
        },
        dispose(){gl.deleteVertexArray(vao);gl.deleteBuffer(buffer);gl.deleteProgram(program);}
    };
}
