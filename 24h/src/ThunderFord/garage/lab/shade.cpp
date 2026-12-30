// Offline visibility baking and contact sheet rasterisation. Public-domain style maths only.
#include <cstdint>
#include <cmath>
#include <algorithm>
#include <vector>
#include <array>
struct V {
    float x,y,z;
    V operator + (V b) const {return {x+b.x,y+b.y,z+b.z};}
    V operator - (V b) const {return {x-b.x,y-b.y,z-b.z};}
    V operator * (float k) const {return {x*k,y*k,z*k};}
    float dot(V a) const {return x*a.x+y*a.y+z*a.z;}
    V cross(V a) const {return {y*a.z-z*a.y,z*a.x-x*a.z,x*a.y-y*a.x};}
    V norm() const {return *this*(1.0f/std::sqrt(std::max(dot(*this),1e-20f)));}
};
static float sat(float k){return std::max(0.f,std::min(1.f,k));}
static inline V getv(const float *p){return {p[0],p[1],p[2]};}

template<bool Color> void raster(const V* xy,int W,int H,float*depth,const int*indices,int T,int* id=nullptr,V* weights=nullptr){
    for(int t=0;t<T;t++){
        const V a=xy[indices[t*3]],b=xy[indices[t*3+1]],c=xy[indices[t*3+2]];
        int xl=std::max(0,(int)std::ceil(std::min({a.x,b.x,c.x}))),xr=std::min(W-1,(int)std::floor(std::max({a.x,b.x,c.x})));
        int yl=std::max(0,(int)std::ceil(std::min({a.y,b.y,c.y}))),yr=std::min(H-1,(int)std::floor(std::max({a.y,b.y,c.y})));
        if(xl>xr||yl>yr)continue;
        V u=b-a,v=c-a;
        float d=u.x*v.y-u.y*v.x;
        if(std::abs(d)<1e-7f || (Color&&d>=0))continue;
        float dx=v.y/d,dy=-v.x/d,ex=-u.y/d,ey=u.x/d;
        for(int y=yl;y<=yr;++y){
            float wb=(xl-a.x)*dx+(y-a.y)*dy,wc=(xl-a.x)*ex+(y-a.y)*ey;
            for(int x=xl;x<=xr;++x,wb+=dx,wc+=ex){
                if(wb<-1e-5f||wc<-1e-5f||wb+wc>1.00001f)continue;
                float z=a.z+u.z*wb+v.z*wc;
                int i=x+W*y;
                if(z>depth[i]){
                    depth[i]=z;
                    if(Color){
                        id[i]=t;
                        weights[i]={1-wb-wc,wb,wc};
                    }
                }
            }
        }
    }
}
extern "C" __declspec(dllexport)
void draw(const V*xy,int W,int H,float*depth,const int*indices,int T,int* id,V* weights){
    raster<true>(xy,W,H,depth,indices,T,id,weights);
}
extern "C" __declspec(dllexport)
void hide(const V*xy,int W,int H,float*depth,const int*indices,int T){
    raster<false>(xy,W,H,depth,indices,T);
}
extern "C" __declspec(dllexport)
void occlusion(const float* vertices,int N,const int*tri,int T,int steps,float*result,float span,float scale,int resolution){
    const int S=resolution;
    std::vector<float> depth(S*S),weights(N);
    std::vector<V> xy(N);
    for(int j=0;j<steps;j++){
        float y=(j+.5f)/steps*2.f-1.f;
        float t=j*2.39996323f,r=std::sqrt(1-y*y);
        V D={std::cos(t)*r,y,std::sin(t)*r};
        V R=(V{0,1,0}.cross(D)).norm(),U=D.cross(R);
        const float s=(S-4)/span;
        for(int i=0;i<N;i++){
            V p=getv(vertices+i*14);
            xy[i]={S*.5f+p.dot(R)*s,S*.5f+p.dot(U)*s,p.dot(D)};
        }
        std::fill(depth.begin(),depth.end(),-1e10f);
        raster<false>(xy.data(),S,S,depth.data(),tri,T);
        for(int i=0;i<N;i++){
            V n=getv(vertices+14*i+3);
            float w=D.dot(n);
            if(w<.025f)continue;
            // Ground bounce is deliberately dimmer.
            w*=1.f+.33f*y;
            V q=xy[i]+V{n.dot(R)*.98f,n.dot(U)*.98f,0};
            int x=(int)std::round(q.x),yy=(int)std::round(q.y);
            if(x<0||x>=S||yy<0||yy>=S)continue;
            float delta=depth[x+S*yy]-q.z;
            float bias=1.55f/s;
            weights[i]+=w;
            if(delta>bias){
                float a=1.f/(1.f+delta*delta/(scale*scale));
                result[i]+=w*(.19f+.81f*a);
            }
        }
    }
    for(int i=0;i<N;i++)result[i]=1.f-.80f*result[i]/std::max(weights[i],1.e-6f);
}

