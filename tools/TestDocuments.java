import dev.orbit.jarvis.DocumentText;
import java.io.*;
import java.util.zip.*;
import java.nio.charset.StandardCharsets;

class TestDocuments{
 static void check(String file,String value,String expected)throws Exception{
    byte[] data=value.getBytes(StandardCharsets.UTF_8);
    if(file.endsWith("docx")||file.endsWith("odt")){
       ByteArrayOutputStream buf=new ByteArrayOutputStream();
       try(ZipOutputStream zip=new ZipOutputStream(buf)){
         zip.putNextEntry(new ZipEntry(file.endsWith("docx")?"word/document.xml":"content.xml"));
         zip.write(data);
       }
       data=buf.toByteArray();
    }
    String actual=DocumentText.extract(file,new ByteArrayInputStream(data));
    if(!actual.equals(expected)) throw new AssertionError(actual);
 }
 public static void main(String[] args)throws Exception{
   check("note.TXT","Чай","Чай");
   check("note.md","# Чай","# Чай");
   check("a.docx","<w:document xmlns:w='urn:word'><w:p><w:r><w:t>При</w:t><w:t>вет</w:t></w:r></w:p><w:p><w:t>Тест</w:t></w:p></w:document>","Привет\nТест");
   check("a.odt","<office xmlns:text='urn:test'><text:p>Привет</text:p></office>","Привет");
   try{check("a.txt","a".repeat(60001),"");throw new AssertionError();}catch(IllegalArgumentException ok){}
   System.out.println("Document tests passed");
 }
}
