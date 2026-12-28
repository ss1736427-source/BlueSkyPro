// Visual-only absolute elevation in the provider's display datum.
// MapLibre's defaultProjectionData.mainMatrix expects normalized Mercator
// coordinates including conformal z, not raw metre heights. No DEM lookup.
export function routeElevationMesh(points, mercator) {
    if(!Array.isArray(points)||points.length<2)return null;
    const data=[];
    let origin=null;
    for(const p of points){
        const c=mercator.fromLngLat([p[0],p[1]],p[2]);
        if(!Number.isFinite(c.x)||!Number.isFinite(c.y)||!Number.isFinite(c.z))return null;
        if(!origin)origin=c;
        const dx=c.x-origin.x;
        data.push(dx-Math.round(dx),c.y-origin.y,c.z);
    }
    return {origin,vertices:new Float32Array(data),count:points.length};
}
export function routeElevationMatrix(m,origin,center) {
    const local=new Float32Array(m);
    const x=origin.x+Math.round(center-origin.x),y=origin.y;
    for(let i=0;i<4;i++)local[12+i]=m[12+i]+m[i]*x+m[i+4]*y;
    return local;
}
export function routeElevationRenderer(gl, mercator) {
    const program=gl.createProgram();
    function attach(type,code) {
        const shader=gl.createShader(type);
        gl.shaderSource(shader,code);
        gl.compileShader(shader);
        if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(shader));
        gl.attachShader(program,shader);gl.deleteShader(shader);
    }
    attach(gl.VERTEX_SHADER,`#version 300 es
        layout(location=0) in vec3 point;
        uniform mat4 projection;
        void main(){gl_Position=projection*vec4(point,1.0);}`);
    attach(gl.FRAGMENT_SHADER,`#version 300 es
        precision mediump float;
        out vec4 result;
        uniform vec3 routeColor;
        void main(){result=vec4(routeColor,1.0);}`);
    gl.linkProgram(program);
    if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));
    const matrix=gl.getUniformLocation(program,'projection');
    const color=gl.getUniformLocation(program,'routeColor');
    const vao=gl.createVertexArray(),buffer=gl.createBuffer();
    let source=null,origin=null,count=0;
    return {
        draw(points,m,center,tone="#55C9C7") {
            if(points.length<2||!m||m.length!==16)return false;
            const oldVao=gl.getParameter(gl.VERTEX_ARRAY_BINDING),oldBuffer=gl.getParameter(gl.ARRAY_BUFFER_BINDING);
            const oldProgram=gl.getParameter(gl.CURRENT_PROGRAM),write=gl.getParameter(gl.DEPTH_WRITEMASK);
            gl.bindVertexArray(vao);gl.bindBuffer(gl.ARRAY_BUFFER,buffer);
            try {
                if(points!==source) {
                    const mesh=routeElevationMesh(points,mercator);
                    if(!mesh)return false;
                    origin=mesh.origin;
                    gl.bufferData(gl.ARRAY_BUFFER,mesh.vertices,gl.STATIC_DRAW);
                    gl.enableVertexAttribArray(0);gl.vertexAttribPointer(0,3,gl.FLOAT,false,12,0);
                    source=points;count=points.length;
                }
                gl.useProgram(program);gl.depthMask(false);
                const rgb=parseInt(tone.slice(1),16);
                gl.uniform3f(color,((rgb>>16)&255)/255,((rgb>>8)&255)/255,(rgb&255)/255);
                gl.uniformMatrix4fv(matrix,false,routeElevationMatrix(m,origin,center));
                gl.drawArrays(gl.LINE_STRIP,0,count);
                return true;
            }finally{
                gl.depthMask(write);gl.useProgram(oldProgram);gl.bindVertexArray(oldVao);gl.bindBuffer(gl.ARRAY_BUFFER,oldBuffer);
            }
        },
        dispose(){gl.deleteVertexArray(vao);gl.deleteBuffer(buffer);gl.deleteProgram(program);}
    };
}
